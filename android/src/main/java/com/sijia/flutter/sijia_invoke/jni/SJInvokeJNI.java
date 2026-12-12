package com.sijia.flutter.sijia_invoke.jni;

import android.util.Log;

import com.sijia.flutter.sijia_invoke.invoke_channel.SJInvokeChannelRegistrar;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;

/**
 * 将 JNI 请求交给同步 InvokeChannel，并为编码响应添加四字节小端长度头。
 */
public class SJInvokeJNI implements java.io.Serializable {
    /**
     * Used to load the 'sijia_invoke' library on application startup.
     * static {
     * try {
     * System.loadLibrary("sijia_invoke");
     * Log.i("SJInvokeJNI", "System.loadLibrary(sijia_invoke) success");
     * } catch (Throwable t) {
     * Log.e("SJInvokeJNI", "System.loadLibrary(sijia_invoke) failed", t);
     * }
     * }
     */

    private static final String TAG = "SJInvokeJNI";
    private static final String LIBRARY_NAME = "sijia_invoke";
    private static final SJInvokeJNI INSTANCE = new SJInvokeJNI();

    private SJInvokeJNI() {
        Log.i(TAG, "SJInvokeJNI()");
    }

    // JNI_OnLoad 会回调 shared()，因此在类初始化完成后再加载动态库。
    public void init() {
        System.loadLibrary(LIBRARY_NAME);
    }

    public static SJInvokeJNI shared() {
        return INSTANCE;
    }

    /**
     * 由 C++ 同步调用；请求缓冲区仅在本次调用期间有效。
     */
    public byte[] handleMessageFromDart(String channel, ByteBuffer message) {
        if (message == null) {
            return null;
        }
        message.clear();
        ByteBuffer response = SJInvokeChannelRegistrar.handleMessageFromDart(channel, message);
        if (response == null) {
            return null;
        }

        // Codec 返回的 position 位于编码数据末尾，使用副本翻转读取。
        ByteBuffer payload = response.duplicate();
        payload.flip();
        int payloadLength = payload.remaining();
        if (payloadLength > Integer.MAX_VALUE - Integer.BYTES) {
            throw new IllegalArgumentException("The encoded response is too large");
        }
        byte[] packet = new byte[Integer.BYTES + payloadLength];
        ByteBuffer.wrap(packet).order(ByteOrder.LITTLE_ENDIAN).putInt(payloadLength);
        payload.get(packet, Integer.BYTES, payloadLength);
        return packet;
    }
}
