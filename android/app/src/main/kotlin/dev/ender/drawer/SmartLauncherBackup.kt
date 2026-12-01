package dev.ender.drawer

import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteException
import android.net.Uri
import java.io.File
import java.io.IOException
import java.util.zip.ZipInputStream

/**
 * Reads the App page out of a Smart Launcher 6 backup (.slbk): a zip that holds the launcher's
 * database at databases/ginlemon.flower.db. Returns its Category and DrawerItem tables as
 * rows; lib/smart_launcher.dart decides what they mean.
 */
object SmartLauncherBackup {
    private const val DATABASE = "databases/ginlemon.flower.db"

    fun read(context: Context, uri: Uri): Map<String, Any?> {
        val dir = File(context.cacheDir, "slbk").apply { deleteRecursively(); mkdirs() }
        val db = File(dir, "launcher.db")
        try {
            val input = context.contentResolver.openInputStream(uri) ?: throw IOException("Could not open the file.")
            ZipInputStream(input).use { zip ->
                while (true) {
                    val entry = zip.nextEntry ?: break
                    if (entry.name == DATABASE) db.outputStream().use { zip.copyTo(it) }
                }
            }
            if (!db.exists()) throw IOException("This is not a Smart Launcher backup.")
            // The database is in WAL mode: open the copy read-write so SQLite can add its side files.
            val flags = SQLiteDatabase.OPEN_READWRITE or SQLiteDatabase.NO_LOCALIZED_COLLATORS
            SQLiteDatabase.openDatabase(db.path, null, flags).use { sql ->
                return mapOf(
                    "categories" to rows(sql, "SELECT id, customLabel, enabled FROM Category ORDER BY position, rowid"),
                    "items" to rows(
                        sql,
                        "SELECT id, parentId, label, categoryId, active, hidden, position, packageName, " +
                            "activityName, userId, intent, deepShortcutId, " +
                            "counterDrawerPanel + counterSearchPanel AS launches " +
                            "FROM DrawerItem ORDER BY position, id",
                    ),
                )
            }
        } catch (e: SQLiteException) {
            throw IOException("This Smart Launcher backup is from a version Drawer cannot read (${e.message}).")
        } finally {
            dir.deleteRecursively()
        }
    }

    private fun rows(sql: SQLiteDatabase, query: String): List<Map<String, Any?>> =
        sql.rawQuery(query, null).use { c ->
            val list = ArrayList<Map<String, Any?>>(c.count)
            while (c.moveToNext()) {
                list.add((0 until c.columnCount).associate { i ->
                    c.getColumnName(i) to when (c.getType(i)) {
                        Cursor.FIELD_TYPE_NULL -> null
                        Cursor.FIELD_TYPE_INTEGER -> c.getLong(i)
                        else -> c.getString(i)
                    }
                })
            }
            list
        }
}
