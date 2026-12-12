//
//  SJInvokeOC.mm
//  sijia_invoke
//
//  Created by Sijia on 2024/4/14.
//

#import "SJInvokeOC.h"
#import "SJInvokeChannelRegistrar.h"
#include <stdlib.h>
#include <string.h>

#if TARGET_OS_IPHONE
#import <Flutter/FlutterCodecs.h>
#else
#import <FlutterMacOS/FlutterCodecs.h>
#endif

extern "C" uint8_t *sijia_invoke_onMethodCall(char *channelPtr, int64_t channelLen, void *messagePtr, int64_t messageLen) {
    // Dart worker threads need a pool for each call, including codec temporaries.
    @autoreleasepool {
        if (channelPtr == NULL || messagePtr == NULL || channelLen < 0 || messageLen < 0) {
            return NULL;
        }
        NSData *channelData = [[NSData alloc] initWithBytes:channelPtr length:(NSUInteger)channelLen];
        NSString *channel = [[FlutterStringCodec sharedInstance] decode:channelData];
        NSData *message = [[NSData alloc] initWithBytes:messagePtr length:(NSUInteger)messageLen];
        NSData *result = [[SJInvokeChannelRegistrar shared] handle:channel message:message];

        NSUInteger payloadLength = result.length;
        if (payloadLength > UINT32_MAX || payloadLength > SIZE_MAX - sizeof(uint32_t)) {
            return NULL;
        }
        uint8_t *packet = (uint8_t *)malloc(sizeof(uint32_t) + payloadLength);
        if (packet == NULL) {
            return NULL;
        }
        uint32_t resultLength = (uint32_t)payloadLength;
        packet[0] = (uint8_t)resultLength;
        packet[1] = (uint8_t)(resultLength >> 8);
        packet[2] = (uint8_t)(resultLength >> 16);
        packet[3] = (uint8_t)(resultLength >> 24);
        if (payloadLength > 0) {
            memcpy(packet + sizeof(uint32_t), result.bytes, payloadLength);
        }

        // The independent malloc packet survives pool drain. Dart copies it and frees it.
        return packet;
    }
}
