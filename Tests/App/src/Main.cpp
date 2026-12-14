#include <cstdio>

#include "FeatureLib/Lib.h"

int main() {
    std::printf("%s %s %d\n", VERSION, RELEASE, featureValue());
    return 0;
}
