//
// Created by Sijia on 2024/11/11.
//

#ifndef HARMONY_SIJIA_INVOKE_LOG_H
#define HARMONY_SIJIA_INVOKE_LOG_H

#include <hilog/log.h>

#define MY_LOG_DOMAIN   0xF0F0
#define MY_LOG_TAG      "sijia_invoke.so"

#define LogD(fmt, ...)   ((void)OH_LOG_Print(LOG_APP, LOG_DEBUG, MY_LOG_DOMAIN, MY_LOG_TAG, fmt, ##__VA_ARGS__))
#define LogI(fmt, ...)   ((void)OH_LOG_Print(LOG_APP, LOG_INFO, MY_LOG_DOMAIN, MY_LOG_TAG, fmt, ##__VA_ARGS__))
#define LogE(fmt, ...)   ((void)OH_LOG_Print(LOG_APP, LOG_ERROR, MY_LOG_DOMAIN, MY_LOG_TAG, fmt, ##__VA_ARGS__))

#endif //HARMONY_SIJIA_INVOKE_LOG_H
