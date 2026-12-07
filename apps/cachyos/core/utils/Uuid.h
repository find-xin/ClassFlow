#pragma once

#include <string>
#include <string_view>

namespace classflow {

std::string generateUuid();
std::string toLowerAscii(std::string_view s);
std::string toUpperAscii(std::string_view s);
std::string trimAscii(std::string_view s);
bool equalsIgnoreCase(std::string_view a, std::string_view b);
bool isValidUuid(std::string_view s);
std::string parseOrDeriveUuid(std::string_view s);
std::string uuidFromSha256Hex(std::string_view hex);

} // namespace classflow
