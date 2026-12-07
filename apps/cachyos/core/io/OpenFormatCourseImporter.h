#pragma once

#include "core/models/Course.h"
#include "core/models/SectionTime.h"
#include <optional>
#include <string>
#include <vector>

namespace classflow {

class OpenFormatCourseImporter {
public:
    struct ImportResult {
        std::vector<Course> courses;
        std::optional<std::vector<SectionTime>> parsedSections;
        std::string detectedFormat;
    };

    ImportResult parse(const std::string& jsonString, const std::string& semesterId) const;
};

} // namespace classflow
