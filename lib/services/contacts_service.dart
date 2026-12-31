import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:image/image.dart' as img;

enum ContactsPermissionResult {
  granted,
  denied,
  permanentlyDenied,
}

class ContactsService {
  static const _channel = MethodChannel('app.auaha.contactphotos/contacts');

  static bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  /// Android 13 to 15 need read access to save to the right account; other
  /// versions only write. iOS has a single contacts permission.
  static Future<PermissionType> _permissionType() async {
    if (!_isAndroid) return PermissionType.readWrite;
    final needsRead = await _channel.invokeMethod<bool>('needsReadAccess');
    return (needsRead ?? false)
        ? PermissionType.readWrite
        : PermissionType.write;
  }

  static Future<bool> hasContactsPermission() async {
    final permissionStatus = await FlutterContacts.permissions.check(
      await _permissionType(),
    );
    return permissionStatus == PermissionStatus.granted ||
        permissionStatus == PermissionStatus.limited;
  }

  static Future<ContactsPermissionResult> requestContactsPermission() async {
    final permissionStatus = await FlutterContacts.permissions.request(
      await _permissionType(),
    );
    if (permissionStatus == PermissionStatus.granted ||
        permissionStatus == PermissionStatus.limited) {
      return ContactsPermissionResult.granted;
    }
    if (permissionStatus == PermissionStatus.permanentlyDenied) {
      return ContactsPermissionResult.permanentlyDenied;
    }
    return ContactsPermissionResult.denied;
  }

  static Future<void> createContact({
    required String companyName,
    required String phoneNumber,
    String url = '',
    Uint8List? photoBytes,
    bool photoAlreadyAdjusted = false,
  }) async {
    final permissionStatus = await FlutterContacts.permissions.request(
      await _permissionType(),
    );
    if (permissionStatus != PermissionStatus.granted &&
        permissionStatus != PermissionStatus.limited) {
      throw Exception('Contacts permission was not granted.');
    }

    final optimizedPhotoBytes = photoAlreadyAdjusted
        ? photoBytes
        : _optimizePhotoForContactBubble(photoBytes);

    if (_isAndroid) {
      await _channel.invokeMethod<void>('create', {
        'name': companyName,
        'phone': phoneNumber,
        'url': url,
        'photo': optimizedPhotoBytes,
      });
      return;
    }

    final contact = Contact(
      name: Name(first: companyName),
      phones: [Phone(number: phoneNumber)],
      websites: [Website(url: url, label: const Label(WebsiteLabel.homepage))],
      photo: optimizedPhotoBytes == null
          ? null
          : Photo(fullSize: optimizedPhotoBytes),
    );

    await FlutterContacts.create(contact);
  }

  static Uint8List? _optimizePhotoForContactBubble(Uint8List? originalBytes) {
    if (originalBytes == null || defaultTargetPlatform != TargetPlatform.iOS) {
      return originalBytes;
    }

    final decoded = img.decodeImage(originalBytes);
    if (decoded == null || decoded.width == 0 || decoded.height == 0) {
      return originalBytes;
    }

    const targetSize = 512;
    const logoInset = 0;
    final maxDimension =
        decoded.width > decoded.height ? decoded.width : decoded.height;
    if (maxDimension == 0) {
      return originalBytes;
    }

    final fitScale = (targetSize - (logoInset * 2)) / maxDimension.toDouble();
    final resizedWidth =
        (decoded.width * fitScale).round().clamp(1, targetSize);
    final resizedHeight =
        (decoded.height * fitScale).round().clamp(1, targetSize);

    final resizedLogo = img.copyResize(
      decoded,
      width: resizedWidth,
      height: resizedHeight,
      interpolation: img.Interpolation.average,
    );

    final flattened = img.Image(
      width: targetSize,
      height: targetSize,
    );

    img.fill(flattened, color: img.ColorRgb8(255, 255, 255));

    final offsetX = (targetSize - resizedLogo.width) ~/ 2;
    final offsetY = (targetSize - resizedLogo.height) ~/ 2;
    img.compositeImage(flattened, resizedLogo, dstX: offsetX, dstY: offsetY);

    return Uint8List.fromList(img.encodeJpg(flattened, quality: 92));
  }
}
