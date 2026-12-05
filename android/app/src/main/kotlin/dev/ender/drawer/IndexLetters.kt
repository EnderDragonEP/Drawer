package dev.ender.drawer

import android.icu.text.AlphabeticIndex
import android.icu.util.ULocale
import java.util.Locale

/**
 * The index letter an app's name is filed under on the index strip, as Android's own
 * collation data has it ([AlphabeticIndex], the index Android's contacts are grouped by), for
 * the language Drawer is in ([locale]):
 *
 *  - Kana by its row of the syllabary: あ か さ た な は ま や ら わ (ガ under か).
 *  - Chinese characters by their first zhuyin symbol (ㄅ ㄆ ㄇ …) in Traditional Chinese as
 *    written in Taiwan, else by the first letter of their pinyin (电话 under D). In Japanese,
 *    under 他 ("other"): a kanji's reading can't be told from the character alone.
 *  - Latin letters by their plain letter (full-width ones too); the Dart side files the usual
 *    ones itself.
 *  - Another script by the letters [locale] has for it, if it has (Cyrillic in Russian).
 *
 * Null for a name that begins with no letter, or with one in a script that has no index here:
 * the app is then filed under #.
 *
 * The indexes are immutable, so the parallel listing of apps may share them.
 */
class IndexLetters(private val locale: Locale) {
    private val chinese = locale.language == "zh"
    private val japanese = locale.language == "ja"

    /** Traditional Chinese as written in Taiwan: by zhuyin. Hong Kong and Macau don't use it. */
    private val zhuyin = chinese &&
        (locale.country == "TW" || (locale.country.isEmpty() && locale.script == "Hant"))

    private val own by lazy { index(ULocale.forLocale(locale)) }
    private val byZhuyin by lazy { index(ULocale("zh_TW@collation=zhuyin")) }
    private val byPinyin by lazy { index(ULocale("zh@collation=pinyin")) }
    private val byKana by lazy { index(ULocale.JAPANESE) }
    private val byLatin by lazy { index(ULocale.ENGLISH) }

    fun of(label: String): String? = try {
        val text = label.trim()
        val first = if (text.isEmpty()) -1 else text.codePointAt(0)
        when {
            first < 0 || !Character.isLetter(first) -> null
            else -> when (Character.UnicodeScript.of(first)) {
                Character.UnicodeScript.LATIN -> letter(byLatin, text)
                Character.UnicodeScript.HIRAGANA, Character.UnicodeScript.KATAKANA -> letter(byKana, text)
                Character.UnicodeScript.HAN -> when {
                    japanese -> OTHER
                    zhuyin -> letter(byZhuyin, text) ?: letter(byPinyin, text)
                    else -> letter(byPinyin, text)
                }
                else -> letter(own, text)
            }
        }
    } catch (e: RuntimeException) {
        // ICU without the data for a locale: the app is filed under #.
        null
    }

    private companion object {
        /** Where Japanese indexes put what isn't kana or Latin. */
        const val OTHER = "他"

        fun index(locale: ULocale): AlphabeticIndex.ImmutableIndex<Any> =
            AlphabeticIndex<Any>(locale).buildImmutableIndex()

        /** The letter [text] is under in [index]; null where it's before, between or past them. */
        fun letter(index: AlphabeticIndex.ImmutableIndex<Any>, text: String): String? {
            val bucket = index.getBucket(index.getBucketIndex(text))
            return if (bucket.labelType == AlphabeticIndex.Bucket.LabelType.NORMAL) bucket.label else null
        }
    }
}
