#pragma once

#if defined(_WIN32)
#define FEATURE_LIB_API __declspec(dllexport)
#else
#define FEATURE_LIB_API
#endif

FEATURE_LIB_API int featureValue();
