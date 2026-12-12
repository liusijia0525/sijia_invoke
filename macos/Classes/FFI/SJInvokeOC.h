//
//  SJInvokeOC.h
//  sijia_invoke
//
//  Created by Sijia on 2024/4/14.
//

#ifndef SJ_INVOKE_OC_H
#define SJ_INVOKE_OC_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Returns an independent malloc-owned packet (uint32 little-endian length + bytes).
// The caller must free it after copying; NULL indicates invalid input/size or allocation failure.
uint8_t *sijia_invoke_onMethodCall(char *channelPtr, int64_t channelLen, void *messagePtr, int64_t messageLen);

#ifdef __cplusplus
}
#endif

#endif
