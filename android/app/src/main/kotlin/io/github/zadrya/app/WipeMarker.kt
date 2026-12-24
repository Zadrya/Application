// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.NoSuchFileException

/**
 * The `wipe-pending` marker that the Dart side writes before a wipe deletes
 * anything (docs/adr/0043-wiping-all-data.md), in the private storage at [base].
 * Kotlin only reads it. Its path and its content are those of `AppDirectories`
 * and `isPendingWipeMarker`: private_surface_store_test.dart compares them.
 */
class WipeMarker(base: File) {
    private val file = File(base, PATH)

    /**
     * Whether a wipe is under way. One that cannot be read counts: an empty
     * widget says nothing, and a name could be of a journal that is gone.
     */
    fun mayBePending(): Boolean = try {
        String(Files.readAllBytes(file.toPath())) == PENDING
    } catch (_: NoSuchFileException) {
        false
    } catch (_: IOException) {
        true
    }

    companion object {
        private const val PATH = "database/wipe-pending"
        private const val PENDING = "pending"
    }
}
