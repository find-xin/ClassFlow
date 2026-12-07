#pragma once

#include "core/utils/Uuid.h"
#include <algorithm>
#include <map>
#include <nlohmann/json.hpp>
#include <set>
#include <string>
#include <vector>

namespace classflow {

class LocalSyncRebase {
public:
    static nlohmann::json normalizedValue(const nlohmann::json& value, const std::string& key = "") {
        if (value.is_object()) {
            nlohmann::json obj = nlohmann::json::object();
            for (auto& [k, v] : value.items()) {
                obj[k] = normalizedValue(v, k);
            }
            return obj;
        }
        if (value.is_array()) {
            std::vector<nlohmann::json> arr;
            arr.reserve(value.size());
            for (const auto& elem : value) {
                arr.push_back(normalizedValue(elem, ""));
            }
            if (key == "customWeeks" || key == "customDaysOfWeek") {
                std::sort(arr.begin(), arr.end(), [](const nlohmann::json& a, const nlohmann::json& b) {
                    return a.dump() < b.dump();
                });
            }
            return nlohmann::json(arr);
        }
        return value;
    }

    template <typename T>
    static std::vector<T> merge(
        const std::vector<T>& baseline,
        const std::vector<T>& local,
        const std::vector<T>& remote) {
        std::map<std::string, const T*> beforeMap;
        for (const auto& b : baseline) {
            std::string key = toLowerAscii(b.id);
            if (beforeMap.find(key) == beforeMap.end()) beforeMap[key] = &b;
        }

        std::map<std::string, const T*> currentMap;
        for (const auto& l : local) {
            std::string key = toLowerAscii(l.id);
            if (currentMap.find(key) == currentMap.end()) currentMap[key] = &l;
        }

        std::vector<T> output;
        output.reserve(remote.size());
        for (const auto& r : remote) {
            std::string key = toLowerAscii(r.id);
            if (beforeMap.find(key) == beforeMap.end() || currentMap.find(key) != currentMap.end()) {
                output.push_back(r);
            }
        }

        for (const auto& item : local) {
            std::string key = toLowerAscii(item.id);
            auto bIt = beforeMap.find(key);
            if (bIt != beforeMap.end() && *(bIt->second) == item) {
                continue;
            }

            auto outIt = std::find_if(output.begin(), output.end(), [&](const T& candidate) {
                return equalsIgnoreCase(candidate.id, item.id);
            });
            if (outIt == output.end()) {
                output.push_back(item);
                continue;
            }
            if (bIt == beforeMap.end()) {
                *outIt = item;
                continue;
            }

            nlohmann::json baseObj = *(bIt->second);
            nlohmann::json updatedObj = item;
            nlohmann::json mergedObj = *outIt;

            std::set<std::string> allKeys;
            for (auto& [k, _] : baseObj.items()) allKeys.insert(k);
            for (auto& [k, _] : updatedObj.items()) allKeys.insert(k);

            for (const auto& k : allKeys) {
                bool hasBase = baseObj.contains(k);
                bool hasUpdated = updatedObj.contains(k);
                if (k == "excludedDates") {
                    std::set<std::string> unionDates;
                    if (mergedObj.contains(k) && mergedObj[k].is_array()) {
                        for (const auto& d : mergedObj[k]) {
                            if (d.is_string()) unionDates.insert(d.get<std::string>());
                        }
                    }
                    if (hasUpdated && updatedObj[k].is_array()) {
                        for (const auto& d : updatedObj[k]) {
                            if (d.is_string()) unionDates.insert(d.get<std::string>());
                        }
                    }
                    mergedObj[k] = std::vector<std::string>(unionDates.begin(), unionDates.end());
                    continue;
                }

                bool same = false;
                if (hasBase && hasUpdated) {
                    same = (normalizedValue(baseObj[k], k) == normalizedValue(updatedObj[k], k));
                } else if (!hasBase && !hasUpdated) {
                    same = true;
                }

                if (!same) {
                    if (hasUpdated) {
                        mergedObj[k] = updatedObj[k];
                    } else {
                        mergedObj.erase(k);
                    }
                }
            }

            *outIt = mergedObj.get<T>();
        }

        return output;
    }
};

} // namespace classflow
