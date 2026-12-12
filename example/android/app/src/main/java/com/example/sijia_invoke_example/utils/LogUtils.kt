package com.example.sijia_invoke_example.utils

import android.util.Log
import com.google.gson.Gson
import com.sijia.flutter.sijia_base_kit.plugin.log.bridge.SJLogInfo
import java.text.SimpleDateFormat
import java.util.Locale

object LogUtils {
    // level
    private val level: SJLogInfo.SJLogLevel = SJLogInfo.SJLogLevel.Info

    // json
    private val gson: Gson by lazy {
        Gson()
    }

    // time
    private val simpleDateFormat by lazy {
        SimpleDateFormat(
            "yyyy-MM-dd HH:mm:ss.SSS", Locale.CHINA
        )
    }

    /**
     * Debug
     */
    @JvmStatic
    fun d(
        msg: String,
        extra: String = "",
        tag: String,
        tag1: String = "",
        tag2: String = "",
        tag3: String = "",
    ) {
        try {
            var str = ""
            if (tag1.isNotEmpty()) {
                str += "[$tag1]"
            }
            if (tag2.isNotEmpty()) {
                str += "[$tag2]"
            }
            if (tag3.isNotEmpty()) {
                str += "[$tag3]"
            }
            if (msg.isNotEmpty()) {
                if (str.isNotEmpty()) {
                    str += " "
                }
                str += "msg:${msg}"
            }
            if (extra.isNotEmpty()) {
                if (str.isNotEmpty()) {
                    str += " <==> "
                }
                str += "extra: $extra"
            }
            Log.d(tag, str)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    @JvmStatic
    @JvmOverloads
    fun d(
        msg: String,
        extra: Map<Any?, Any?>? = null,
        tag: String,
        tag1: String = "",
        tag2: String = "",
        tag3: String = "",
    ) {
        try {
            this.d(
                msg = msg,
                extra = gson.toJson(extra),
                tag = tag,
                tag1 = tag1,
                tag2 = tag2,
                tag3 = tag3,
            )
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    /**
     * Info
     */
    @JvmStatic
    fun i(
        msg: String,
        extra: String = "",
        tag: String,
        tag1: String = "",
        tag2: String = "",
        tag3: String = "",
    ) {
        try {
            var str = ""
            if (tag1.isNotEmpty()) {
                str += "[$tag1]"
            }
            if (tag2.isNotEmpty()) {
                str += "[$tag2]"
            }
            if (tag3.isNotEmpty()) {
                str += "[$tag3]"
            }
            if (msg.isNotEmpty()) {
                if (str.isNotEmpty()) {
                    str += " "
                }
                str += "msg:${msg}"
            }
            if (extra.isNotEmpty()) {
                if (str.isNotEmpty()) {
                    str += " <==> "
                }
                str += "extra: $extra"
            }
            Log.i(tag, str)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    @JvmStatic
    @JvmOverloads
    fun i(
        msg: String,
        extra: Map<Any?, Any?>? = null,
        tag: String,
        tag1: String = "",
        tag2: String = "",
        tag3: String = "",
    ) {
        try {
            this.i(
                msg = msg,
                extra = gson.toJson(extra),
                tag = tag,
                tag1 = tag1,
                tag2 = tag2,
                tag3 = tag3,
            )
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }


    /**
     * Error
     */
    @JvmStatic
    fun e(
        msg: String,
        extra: String = "",
        tag: String,
        tag1: String = "",
        tag2: String = "",
        tag3: String = "",
    ) {
        try {
            var str = ""
            if (tag1.isNotEmpty()) {
                str += "[$tag1]"
            }
            if (tag2.isNotEmpty()) {
                str += "[$tag2]"
            }
            if (tag3.isNotEmpty()) {
                str += "[$tag3]"
            }
            if (msg.isNotEmpty()) {
                if (str.isNotEmpty()) {
                    str += " "
                }
                str += "msg:${msg}"
            }
            if (extra.isNotEmpty()) {
                if (str.isNotEmpty()) {
                    str += " <==> "
                }
                str += "extra: $extra"
            }
            Log.e(tag, str)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    @JvmStatic
    @JvmOverloads
    fun e(
        msg: String,
        extra: Map<Any?, Any?>? = null,
        tag: String,
        tag1: String = "",
        tag2: String = "",
        tag3: String = "",
    ) {
        try {
            this.e(
                msg = msg,
                extra = gson.toJson(extra),
                tag = tag,
                tag1 = tag1,
                tag2 = tag2,
                tag3 = tag3,
            )
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }
}
