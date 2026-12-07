#include "core/CoreVersion.h"

#include <gtest/gtest.h>

TEST(SmokeTest, CoreVersionMatchesBaseline) {
    EXPECT_EQ(classflow::coreVersion(), "1.2.0");
}
