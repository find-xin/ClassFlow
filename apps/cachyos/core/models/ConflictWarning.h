#pragma once

#include <sstream>
#include <string>
#include <vector>

namespace classflow {

struct ConflictWarning {
    std::string itemAId;
    std::string itemBId;
    std::string itemATitle;
    std::string itemBTitle;
    std::string date;
    std::vector<int> overlappingSections;
    std::string message;

    bool operator==(const ConflictWarning&) const = default;

    std::string id() const { return itemAId + "_" + itemBId + "_" + date; }

    static std::string buildDefaultMessage(const std::string& aTitle,
                                           const std::string& bTitle,
                                           const std::string& date,
                                           const std::vector<int>& sections) {
        std::ostringstream oss;
        for (size_t i = 0; i < sections.size(); ++i) {
            if (i > 0) oss << ", ";
            oss << sections[i];
        }
        return "课程「" + aTitle + "」与「" + bTitle + "」在 " + date + " 第 " + oss.str() + " 节存在时间冲突";
    }
};

} // namespace classflow
