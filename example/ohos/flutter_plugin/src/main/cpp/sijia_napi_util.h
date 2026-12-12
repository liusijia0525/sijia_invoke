/*
 * Copyright (c) 2023 Hunan OpenValley Digital Industry Development Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

#ifndef HARMONY_SIJIA_NAPI_UTIL_H
#define HARMONY_SIJIA_NAPI_UTIL_H

#include <stdint.h>
#include <stddef.h>
#include <memory>
#include <string>
#include <vector>
#include <cstring>
#include <napi/native_api.h>
#include "sijia_invoke_log.h"

// 参考：fml/platform/ohos/napi_util.h
namespace sijia {

    namespace napi {
        /**
         * 创建 napi value
         */
        napi_value NapiCreateString(napi_env env, const char *str);
        napi_value NapiCreateInt32(napi_env env, int32_t value);
        napi_value NapiCreateInt64(napi_env env, int64_t value);
        napi_value NapiCreateDouble(napi_env env, double value);

        /**
         * 判断 napi value 类型
         */
        bool NapiIsNull(napi_env env, napi_value value);
        bool NapiIsType(napi_env env, napi_value value, napi_valuetype type);
        bool NapiIsNotType(napi_env env, napi_value value, napi_valuetype type);
        bool NapiIsArrayBuffer(napi_env env, napi_value value);
        
        /**
         * 数据转换
         */
        const char* GetCString(napi_env env, napi_value value);
        int32_t NapiGetString(napi_env env, napi_value arg, std::string &strValue);
        int32_t NapiGetArrayString(napi_env env, napi_value arg, std::vector<std::string> &arrayString);
        int32_t NapiGetArrayBuffer(napi_env env, napi_value arg, void **arrayBuffer, size_t *length);

        /**
         * 创建ArrayBuffer
         */
        napi_value NapiCreateArrayBuffer(napi_env env, const void *data, size_t length);
        
        /**
         * 获取异常描述
         */
        std::string NapiGetLastError(napi_env env, napi_status status);
        
        /**
         * 调用JS方法
         */
        napi_value NapiInvokeJsMethod(napi_env js_env, napi_ref js_obj_ref, const char *methodName, size_t argc, const napi_value *argv);
    } // namespace napi

} // namespace sijia

#endif // HARMONY_SIJIA_NAPI_UTIL_H
