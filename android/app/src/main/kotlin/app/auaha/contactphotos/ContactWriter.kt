package app.auaha.contactphotos

import android.accounts.Account
import android.content.ContentProviderOperation
import android.content.ContentResolver
import android.net.Uri
import android.os.Build
import android.provider.ContactsContract
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.provider.ContactsContract.CommonDataKinds.StructuredName
import android.provider.ContactsContract.CommonDataKinds.Website
import android.provider.ContactsContract.Data
import android.provider.ContactsContract.RawContacts
import java.io.IOException

/**
 * Creates a contact without reading any back. flutter_contacts looks the new
 * contact up again after saving it, which needs READ_CONTACTS everywhere.
 */
object ContactWriter {
    /** Android 13 to 15 only give out the default account with READ_CONTACTS. */
    val needsReadAccess: Boolean
        get() = Build.VERSION.SDK_INT in 33..35

    fun create(
        resolver: ContentResolver,
        name: String,
        phone: String,
        url: String,
        photo: ByteArray?,
    ) {
        // A null account lets the system choose. The columns must still be set:
        // the contacts provider crashes on an insert with no values.
        val account = defaultAccount(resolver)
        val ops =
            arrayListOf(
                ContentProviderOperation
                    .newInsert(RawContacts.CONTENT_URI)
                    .withValue(RawContacts.ACCOUNT_TYPE, account?.type)
                    .withValue(RawContacts.ACCOUNT_NAME, account?.name)
                    .build(),
            )
        ops += dataRow(StructuredName.CONTENT_ITEM_TYPE)
            .withValue(StructuredName.GIVEN_NAME, name)
            .build()
        ops += dataRow(Phone.CONTENT_ITEM_TYPE)
            .withValue(Phone.NUMBER, phone)
            .withValue(Phone.TYPE, Phone.TYPE_MOBILE)
            .build()
        if (url.isNotBlank()) {
            ops += dataRow(Website.CONTENT_ITEM_TYPE)
                .withValue(Website.URL, url)
                .withValue(Website.TYPE, Website.TYPE_HOMEPAGE)
                .build()
        }

        val results = resolver.applyBatch(ContactsContract.AUTHORITY, ops)
        val rawContactUri =
            results.firstOrNull()?.uri ?: throw IOException("The contact was not saved.")

        if (photo != null) {
            try {
                savePhoto(resolver, rawContactUri, photo)
            } catch (e: Exception) {
                // Without this, trying again would leave a duplicate contact.
                runCatching { resolver.delete(rawContactUri, null, null) }
                throw e
            }
        }
    }

    private fun dataRow(mimeType: String): ContentProviderOperation.Builder =
        ContentProviderOperation
            .newInsert(Data.CONTENT_URI)
            .withValueBackReference(Data.RAW_CONTACT_ID, 0)
            .withValue(Data.MIMETYPE, mimeType)

    private fun savePhoto(resolver: ContentResolver, rawContactUri: Uri, photo: ByteArray) {
        val photoUri =
            Uri.withAppendedPath(rawContactUri, RawContacts.DisplayPhoto.CONTENT_DIRECTORY)
        val file =
            resolver.openAssetFileDescriptor(photoUri, "rw")
                ?: throw IOException("The photo was not saved.")
        file.use { fd -> fd.createOutputStream().use { it.write(photo) } }
    }

    /**
     * The account new contacts should sync to. From Android 16 the system
     * applies it itself, and before 13 there is no way to ask.
     */
    private fun defaultAccount(resolver: ContentResolver): Account? {
        if (!needsReadAccess) return null
        return try {
            ContactsContract.Settings.getDefaultAccount(resolver)
        } catch (e: Exception) {
            null
        }
    }
}
