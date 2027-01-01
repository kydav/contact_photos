import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:contact_photos/models/company_image_option.dart';
import 'package:contact_photos/models/company_search_result.dart';
import 'package:contact_photos/screens/contact_creation_page/update_name_dialog.dart';
import 'package:contact_photos/screens/paywall/paywall_screen.dart';
import 'package:contact_photos/services/analytics_service.dart';
import 'package:contact_photos/services/contacts_service.dart';
import 'package:contact_photos/services/preferences_service.dart';
import 'package:contact_photos/ui/app_text_field.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:image/image.dart' as img;
import 'package:image_cropper/image_cropper.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

typedef ContactCreatedCallback = void Function();

enum _BubbleBackground {
  white,
  black,
}

class ContactCreationPage extends HookWidget {
  const ContactCreationPage({
    required this.company,
    required this.imageOption,
    required this.onContactCreated,
    super.key,
  });

  final CompanySearchResult company;
  final CompanyImageOption imageOption;
  final ContactCreatedCallback onContactCreated;

  static bool _hasTransparency(Uint8List sourceBytes) {
    final decoded = img.decodeImage(sourceBytes);
    if (decoded == null || decoded.width == 0 || decoded.height == 0) {
      return false;
    }

    for (var y = 0; y < decoded.height; y++) {
      for (var x = 0; x < decoded.width; x++) {
        if (decoded.getPixel(x, y).a < 255) {
          return true;
        }
      }
    }
    return false;
  }

  static Uint8List _composeBubbleReadyImage(
    Uint8List sourceBytes,
    _BubbleBackground background,
  ) {
    final decoded = img.decodeImage(sourceBytes);
    if (decoded == null || decoded.width == 0 || decoded.height == 0) {
      return sourceBytes;
    }

    const targetSize = 512;
    final maxDimension =
        decoded.width > decoded.height ? decoded.width : decoded.height;
    if (maxDimension == 0) {
      return sourceBytes;
    }

    final fitScale = targetSize / maxDimension.toDouble();
    final resizedWidth =
        (decoded.width * fitScale).round().clamp(1, targetSize);
    final resizedHeight =
        (decoded.height * fitScale).round().clamp(1, targetSize);

    final resized = img.copyResize(
      decoded,
      width: resizedWidth,
      height: resizedHeight,
      interpolation: img.Interpolation.average,
    );

    final canvas = img.Image(width: targetSize, height: targetSize);
    final color = background == _BubbleBackground.black
        ? img.ColorRgb8(0, 0, 0)
        : img.ColorRgb8(255, 255, 255);
    img.fill(canvas, color: color);

    final offsetX = (targetSize - resized.width) ~/ 2;
    final offsetY = (targetSize - resized.height) ~/ 2;
    img.compositeImage(canvas, resized, dstX: offsetX, dstY: offsetY);

    return Uint8List.fromList(img.encodeJpg(canvas, quality: 92));
  }

  static Uint8List _encodeCropperImage(
    img.Image image, {
    required bool preserveTransparency,
    int jpgQuality = 95,
  }) {
    return Uint8List.fromList(
      preserveTransparency
          ? img.encodePng(image)
          : img.encodeJpg(image, quality: jpgQuality),
    );
  }

  static Uint8List _prepareSourceBytesForCropper(
    Uint8List sourceBytes, {
    required bool preserveTransparency,
  }) {
    final decoded = img.decodeImage(sourceBytes);
    if (decoded == null || decoded.width == 0 || decoded.height == 0) {
      return sourceBytes;
    }

    final aspectRatio = decoded.width / decoded.height;
    final needsPadding = aspectRatio > 1.2 || aspectRatio < 0.83;
    if (!needsPadding) {
      return sourceBytes;
    }

    final maxDim =
        decoded.width > decoded.height ? decoded.width : decoded.height;
    final canvasSize = (maxDim * 1.28).round();

    final canvas = img.Image(width: canvasSize, height: canvasSize);
    img.fill(
      canvas,
      color: preserveTransparency
          ? img.ColorRgba8(0, 0, 0, 0)
          : img.ColorRgb8(255, 255, 255),
    );

    final offsetX = (canvas.width - decoded.width) ~/ 2;
    final offsetY = (canvas.height - decoded.height) ~/ 2;
    img.compositeImage(canvas, decoded, dstX: offsetX, dstY: offsetY);

    return _encodeCropperImage(
      canvas,
      preserveTransparency: preserveTransparency,
    );
  }

  static Future<Uint8List?> _cropWithImageCropper(Uint8List sourceBytes) async {
    final isSupportedMobilePlatform =
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (!isSupportedMobilePlatform) {
      return null;
    }

    final preserveTransparency = _hasTransparency(sourceBytes);
    final preparedBytes = _prepareSourceBytesForCropper(
      sourceBytes,
      preserveTransparency: preserveTransparency,
    );
    final fileExtension = preserveTransparency ? 'png' : 'jpg';

    final inputFile = File(
      '${Directory.systemTemp.path}/contact_photo_${DateTime.now().millisecondsSinceEpoch}.$fileExtension',
    );
    await inputFile.writeAsBytes(preparedBytes, flush: true);

    final croppedFile = await ImageCropper().cropImage(
      sourcePath: inputFile.path,
      compressQuality: preserveTransparency ? 100 : 92,
      compressFormat: preserveTransparency
          ? ImageCompressFormat.png
          : ImageCompressFormat.jpg,
      maxWidth: 512,
      maxHeight: 512,
      aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Adjust Contact Image',
          lockAspectRatio: true,
          hideBottomControls: false,
          cropStyle: CropStyle.circle,
        ),
        IOSUiSettings(
            title: 'Adjust Contact Image',
            aspectRatioLockEnabled: true,
            resetAspectRatioEnabled: false,
            embedInNavigationController: true,
            cropStyle: CropStyle.circle),
      ],
    );

    if (croppedFile == null) {
      return null;
    }

    return File(croppedFile.path).readAsBytes();
  }

  @override
  Widget build(BuildContext context) {
    final phoneController = useTextEditingController();
    final isSaving = useState(false);
    final isCropping = useState(false);
    final localError = useState<String?>(null);
    final contactName = useState(company.name);
    final currentPhotoBytes = useState<Uint8List>(imageOption.bytes);
    final wasCropped = useState(false);
    final bubbleBackground = useState(_BubbleBackground.white);
    final theme = Theme.of(context);

    final hasTransparentBackground = useMemoized(
      () => _hasTransparency(currentPhotoBytes.value),
      [currentPhotoBytes.value],
    );

    final previewPhotoBytes = useMemoized(
      () => hasTransparentBackground
          ? _composeBubbleReadyImage(
              currentPhotoBytes.value, bubbleBackground.value)
          : currentPhotoBytes.value,
      [
        currentPhotoBytes.value,
        hasTransparentBackground,
        bubbleBackground.value
      ],
    );

    Future<void> cropImage() async {
      if (isCropping.value) {
        return;
      }

      unawaited(AnalyticsService.creationPageCropTapped());
      isCropping.value = true;
      localError.value = null;
      try {
        final cropped = await _cropWithImageCropper(currentPhotoBytes.value);
        if (cropped != null && cropped.isNotEmpty) {
          currentPhotoBytes.value = cropped;
          wasCropped.value = true;
        }
      } catch (error) {
        localError.value = 'Could not open image cropper: $error';
      } finally {
        isCropping.value = false;
      }
    }

    Future<void> createContact() async {
      final permissionGranted =
          await ContactsService.requestContactsPermission();
      if (permissionGranted != ContactsPermissionResult.granted) {
        localError.value =
            'Please grant contacts permission to create contact. Please visit settings and allow contacts access to create contact.';
        return;
      }

      final phoneNumber = phoneController.text.trim();
      if (phoneNumber.isEmpty) {
        localError.value = 'Please enter a phone number.';
        return;
      }

      unawaited(AnalyticsService.creationPageCreateContactButtonTapped(
          successful: false));

      // Paywall gate: skipped when PAYWALL_ENABLED=false (beta builds).
      const paywallEnabled =
          bool.fromEnvironment('PAYWALL_ENABLED', defaultValue: true);
      if (paywallEnabled) {
        final isUnlocked = await PreferencesService.isPurchaseUnlocked();
        if (!isUnlocked) {
          final count = await PreferencesService.getContactsCreated();
          if (count >= 3) {
            if (!context.mounted) return;
            unawaited(AnalyticsService.creationPagePaywallDialogShown());
            final unlocked = await PaywallScreen.show(context);
            if (unlocked != true) {
              return;
            }
          }
        }
      }

      isSaving.value = true;
      localError.value = null;

      try {
        await ContactsService.createContact(
          companyName: contactName.value,
          phoneNumber: phoneNumber,
          url: company.websiteUrl,
          photoBytes: previewPhotoBytes,
          photoAlreadyAdjusted: wasCropped.value || hasTransparentBackground,
        );
        await PreferencesService.incrementContactsCreated();
        unawaited(AnalyticsService.creationPageCreateContactButtonTapped(
            successful: true));
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Created contact for ${contactName.value}.')),
        );
        onContactCreated();
      } catch (error) {
        if (!context.mounted) return;
        final message = 'Failed to create contact: $error';
        localError.value = message;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      } finally {
        isSaving.value = false;
      }
    }

    final contactsPermissionState = useState<ContactsPermissionResult?>(null);
    useEffect(() {
      ContactsService.hasContactsPermission().then((hasPermission) {
        contactsPermissionState.value = hasPermission
            ? ContactsPermissionResult.granted
            : ContactsPermissionResult.denied;
      });
      return null;
    }, []);

    useOnAppLifecycleStateChange((previous, next) {
      switch (next) {
        case AppLifecycleState.resumed:
          unawaited(
              ContactsService.hasContactsPermission().then((hasPermission) {
            contactsPermissionState.value = hasPermission
                ? ContactsPermissionResult.granted
                : ContactsPermissionResult.denied;
          }));
          break;
        case AppLifecycleState.inactive:
        case AppLifecycleState.paused:
        case AppLifecycleState.hidden:
        case AppLifecycleState.detached:
          break;
      }
    });

    return SingleChildScrollView(
        child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 30, 2, 20),
          child: GlassCard(
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 2, 2, 2),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipOval(
                        child: Container(
                          width: 140,
                          height: 140,
                          color:
                              bubbleBackground.value == _BubbleBackground.black
                                  ? Colors.black
                                  : Colors.white,
                          child: Image.memory(
                            previewPhotoBytes,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // Inset clear of the crop and edit buttons on
                          // the right (and evenly on the left to stay
                          // centred), so long text can't cover them.
                          Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 56),
                              child: Column(
                                children: [
                                  Text(
                                    contactName.value,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    company.websiteUrl,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyLarge,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Buttons last so they sit on top of the text.
                Positioned(
                  top: 2,
                  right: 0,
                  child: GlassButton(
                    shape: const LiquidRoundedRectangle(borderRadius: 40),
                    enabled: !isSaving.value && !isCropping.value,
                    onTap: cropImage,
                    icon: Icon(Icons.crop,
                        color: Theme.of(context).colorScheme.onSurface),
                    settings: LiquidGlassSettings(
                      thickness: 5,
                      ambientStrength: 0.5,
                      lightIntensity: 0.8,
                      lightAngle: 0.75 * math.pi,
                      glassColor: Colors.blue.withValues(alpha: 0.1),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 2,
                  right: 0,
                  child: GlassButton(
                    enabled: !isSaving.value,
                    onTap: () async {
                      unawaited(
                          AnalyticsService.creationPageEditContactNameTapped());
                      final updatedName = await showModalBottomSheet<String>(
                        context: context,
                        backgroundColor: Colors.transparent,
                        isScrollControlled: true,
                        builder: (sheetContext) =>
                            UpdateNameDialog(name: contactName.value),
                      );

                      if (updatedName != null && updatedName.isNotEmpty) {
                        unawaited(AnalyticsService
                            .creationPageEditContactNameDialogSaved(
                                name: updatedName));
                        contactName.value = updatedName;
                      }
                    },
                    icon: Icon(Icons.edit,
                        color: Theme.of(context).colorScheme.onSurface),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (hasTransparentBackground) ...[
          const SizedBox(height: 8),
          const Text('Transparent background detected. Bubble background:'),
          RadioGroup<_BubbleBackground>(
            groupValue: bubbleBackground.value,
            onChanged: (value) {
              if (!isSaving.value && value != null) {
                bubbleBackground.value = value;
              }
            },
            child: const Column(
              children: [
                RadioListTile<_BubbleBackground>(
                  dense: true,
                  value: _BubbleBackground.white,
                  title: Text('White'),
                  contentPadding: EdgeInsets.zero,
                ),
                RadioListTile<_BubbleBackground>(
                  dense: true,
                  value: _BubbleBackground.black,
                  title: Text('Black'),
                  contentPadding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 4),
        AppTextField(
          controller: phoneController,
          keyboardType: TextInputType.phone,
          placeholder: 'Enter phone number',
          placeholderStyle:
              TextStyle(color: Theme.of(context).colorScheme.onSurface),
          textStyle: TextStyle(color: Theme.of(context).colorScheme.onSurface),
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
          ],
        ),
        const SizedBox(height: 10),
        GlassButton.custom(
          height: 56,
          enabled: !isSaving.value,
          onTap: () => unawaited(createContact()),
          shape: const LiquidRoundedRectangle(borderRadius: 40),
          child: const Text('Create Contact'),
        ),
        if (isSaving.value) ...[
          const SizedBox(height: 8),
          const LinearProgressIndicator(),
        ],
        if (contactsPermissionState.value !=
            ContactsPermissionResult.granted) ...[
          const SizedBox(height: 20),
          Text(
            localError.value ??
                'Please grant contacts permission to create contact. Please visit settings and allow contacts access to create contact.',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 8),
          GlassButton.custom(
            height: 56,
            shape: const LiquidRoundedRectangle(borderRadius: 40),
            onTap: () => unawaited(FlutterContacts.permissions.openSettings()),
            child: const Text('Open Settings'),
          ),
        ]
      ],
    ));
  }
}
