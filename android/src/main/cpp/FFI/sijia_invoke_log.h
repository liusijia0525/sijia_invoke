//
// Created by Sijia on 2024/4/14.
//

#ifndef ANDROID_SIJIA_INVOKE_LOG_H
#define ANDROID_SIJIA_INVOKE_LOG_H

#include <android/log.h>

#define LOG_TAG "sijia_invoke"
#define LOGD(...) __android_log_print(ANDROID_LOG_DEBUG, LOG_TAG, __VA_ARGS__)
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

#endif //ANDROID_SIJIA_INVOKE_LOG_H
