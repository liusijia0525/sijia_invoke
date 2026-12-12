//
// Created by Sijia on 2024/11/11.
//

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <pthread.h>

extern "C" __attribute__((visibility("default"))) __attribute__((used))
uint8_t* send_message_to_platform(char *channel, uint8_t *method_call_data);
