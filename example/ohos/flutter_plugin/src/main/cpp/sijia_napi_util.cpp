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

#include "sijia_napi_util.h"
#include <new>

namespace sijia {

    namespace napi {

        const char* GetCString(napi_env env, napi_value value) {
            size_t str_len = 0;

            // 先获取长度（不包括 '\0' 终止符）
            if (napi_get_value_string_utf8(env, value, nullptr, 0, &str_len) != napi_ok) {
                return nullptr;
            }

            // 为字符串数据分配内存，多留 1 位给 '\0'
            char* buffer = new (std::nothrow) char[str_len + 1];
            if (buffer == nullptr) {
                return nullptr;
            }
            if (napi_get_value_string_utf8(env, value, buffer, str_len + 1, &str_len) != napi_ok) {
                delete[] buffer;
                return nullptr;
            }

            return buffer; // 使用后请记得 delete[] buffer
        }

        napi_value NapiCreateString(napi_env env, const char *str) {
            napi_value result = nullptr;
            if (str == nullptr || napi_create_string_utf8(env, str, strlen(str), &result) != napi_ok) {
                return nullptr;
            }
            return result;
        }

        napi_value NapiCreateInt32(napi_env env, int32_t value) {
            napi_value result = nullptr;
            if (napi_create_int32(env, value, &result) != napi_ok) {
                return nullptr;
            }
            return result;
        }

        napi_value NapiCreateInt64(napi_env env, int64_t value) {
            napi_value result = nullptr;
            if (napi_create_int64(env, value, &result) != napi_ok) {
                return nullptr;
            }
            return result;
        }

        napi_value NapiCreateDouble(napi_env env, double value) {
            napi_value result = nullptr;
            if (napi_create_double(env, value, &result) != napi_ok) {
                return nullptr;
            }
            return result;
        }

        bool NapiIsNull(napi_env env, napi_value value) {
            return value == nullptr || NapiIsType(env, value, napi_null); 
        }
        
        bool NapiIsType(napi_env env, napi_value value, napi_valuetype type) {
            if (value == nullptr) {
                return false;
            }
            napi_status status;
            napi_valuetype argType;
            status = napi_typeof(env, value, &argType);
            return status == napi_ok && type == argType;
        }
        
        bool NapiIsNotType(napi_env env, napi_value value, napi_valuetype type) {
            return !NapiIsType(env, value, type);
        }
        
        bool NapiIsArrayBuffer(napi_env env, napi_value value) {
            bool result = false;
            return value != nullptr && napi_is_arraybuffer(env, value, &result) == napi_ok && result;
        }
        
        int32_t NapiGetString(napi_env env, napi_value arg, std::string &strValue) {
            napi_status status;
        
            // null
            if (NapiIsType(env, arg, napi_null)) {
                LogE("sijia::napi:: NapiGetString(), is null.");
                strValue.clear();
                return 0;
            }
    
            // 不是字符串
            if (!NapiIsType(env, arg, napi_string)) {
                LogE("sijia::napi:: NapiGetString(), is not string.");
                return -1;
            }
        
            // 获取字符串长度
            size_t str_len;
            status = napi_get_value_string_utf8(env, arg, nullptr, 0, &str_len);
            if (status != napi_ok) {
                LogE("sijia::napi:: NapiGetString(), napi_get_value_string_utf8(), 111, status=%{public}d", status);
                return status;
            }
        
            // 读取字符串
            size_t copy_length = str_len + 1;
            std::vector<char> buff(copy_length);
            status = napi_get_value_string_utf8(env, arg, static_cast<char *>(buff.data()), copy_length, &copy_length);
            if (status != napi_ok) {
                LogE("sijia::napi:: NapiGetString(), napi_get_value_string_utf8(), 222, status=%{public}d", status);
                return status;
            }
            strValue.assign(buff.data(), copy_length);
        
            return 0;
        }
        
        int32_t NapiGetArrayString(napi_env env, napi_value arg, std::vector<std::string> &arrayString) {
            uint32_t arrayLength;
            napi_status status = napi_get_array_length(env, arg, &arrayLength);
            if (status != napi_ok) {
                LogE("sijia::napi:: NapiGetArrayString(), napi_get_array_length(), status=%{public}d", status);
                return status;
            }
            for (uint32_t i = 0; i < arrayLength; i++) {
                napi_value element = nullptr;
                status = napi_get_element(env, arg, i, &element);
                if (status != napi_ok) {
                    return status;
                }
                std::string str;
                int32_t result = NapiGetString(env, element, str);
                if (result != 0) {
                    return result;
                }
                arrayString.push_back(str);
            }
            return 0;
        }
        
        int32_t NapiGetArrayBuffer(napi_env env, napi_value arg, void **arrayBuffer, size_t *length) {
            napi_status status;
            if (arg == nullptr || arrayBuffer == nullptr || length == nullptr) {
                return -1;
            }
            *arrayBuffer = nullptr;
            *length = 0;
        
            if (!NapiIsArrayBuffer(env, arg)) {
                return -2;
            }
        
            status = napi_get_arraybuffer_info(env, arg, arrayBuffer, length);
            if (status != napi_ok) {
                LogE("sijia::napi:: NapiGetArrayBuffer(), napi_get_arraybuffer_info(), status=%{public}d", status);
                return -3;
            }
        
            if (*arrayBuffer == nullptr && *length != 0) {
                return -4;
            }
        
            return 0;
        }
        
        napi_value NapiCreateArrayBuffer(napi_env env, const void *data, size_t length) {
            if (data == nullptr && length != 0) {
                return nullptr;
            }
        
            void *buffer = nullptr;
            napi_value result = nullptr;
            napi_status status = napi_create_arraybuffer(env, length, &buffer, &result);
            if (status != napi_ok) {
                LogE("sijia::napi:: NapiCreateArrayBuffer(), napi_create_arraybuffer(), status=%{public}d", status);
                return nullptr;
            }
            if (length != 0) {
                if (buffer == nullptr) {
                    return nullptr;
                }
                memcpy(buffer, data, length);
            }
            return result;
        }
        
        std::string NapiGetLastError(napi_env env, napi_status status) {
            std::string ret("Napi Error:");
            ret += std::to_string(status);
        
            const napi_extended_error_info *error_info = nullptr;
            if (napi_get_last_error_info(env, &error_info) == napi_ok && error_info != nullptr &&
                error_info->error_message != nullptr) {
                ret += error_info->error_message;
            }
            return ret;
        }
        
        napi_value NapiInvokeJsMethod(napi_env js_env,
                                        napi_ref js_obj_ref, 
                                        const char *methodName, 
                                        size_t argc,
                                        const napi_value *argv) {
            LogD("sijia_message_loop:: NapiInvokeJsMethod(), methodName=%{public}s", methodName);
            LogD("sijia_message_loop:: NapiInvokeJsMethod(), argc=%{public}s", std::to_string(argc).c_str());
            for (size_t i = 0; i < argc; i++) {
                if (NapiIsType(js_env, argv[i], napi_string)) {
                    std::unique_ptr<const char[]> str(GetCString(js_env, argv[i]));
                    if (str == nullptr) {
                        return nullptr;
                    }
                    LogD("sijia_message_loop:: NapiInvokeJsMethod(), argv[%{public}zu]=%{public}s", i, str.get());
                }
            }
            
            // 调用JS方法
            napi_value js_obj = nullptr;
            napi_value js_func = nullptr;
            napi_value result = nullptr;
    
            napi_status status = napi_get_reference_value(js_env, js_obj_ref, &js_obj);
            if (status != napi_ok || js_obj == nullptr) {
                LogE("sijia::napi:: NapiInvokeJsMethod(), napi_get_reference_value(), status=%{public}d", status);
                return nullptr;
            }
            status = napi_get_named_property(js_env, js_obj, methodName, &js_func);
            if (status != napi_ok || js_func == nullptr) {
                LogE("sijia::napi:: NapiInvokeJsMethod(), napi_get_named_property(), status=%{public}d", status);
                return nullptr;
            }
            status = napi_call_function(js_env, js_obj, js_func, argc, argv, &result);
            if (status != napi_ok) {
                LogE("sijia::napi:: NapiInvokeJsMethod(), napi_call_function(), status=%{public}d", status);
                return nullptr;
            }

            return result;
        }
    
    } // end namespace napi
} // end namespace sijia
