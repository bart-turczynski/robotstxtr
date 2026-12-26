#ifndef ROBOTSTXTBING_METADATA_H_
#define ROBOTSTXTBING_METADATA_H_

#include <cstddef>
#include <cstdint>
#include <memory>
#include <optional>
#include <string>
#include <utility>
#include <vector>

namespace robotstxtbing {

struct SitemapEntry {
  std::string value;
  std::size_t line;
};

enum class CrawlDelayValueStatus { parsed, empty, invalid, overflow };

struct AgentReference {
  std::string value;
  std::size_t line;
};

// A read-only list of User-agent declarations. Copies share the one list, so
// all Crawl-delay entries of a group together hold its names once.
class AgentList {
 public:
  using value_type = AgentReference;
  using size_type = std::size_t;
  using const_iterator = std::vector<AgentReference>::const_iterator;

  AgentList() = default;
  AgentList(std::vector<AgentReference> agents)
      : agents_(agents.empty()
                    ? nullptr
                    : std::make_shared<const std::vector<AgentReference>>(
                          std::move(agents))) {}

  const std::vector<AgentReference>& items() const noexcept {
    static const std::vector<AgentReference> none;
    return agents_ == nullptr ? none : *agents_;
  }
  bool empty() const noexcept { return items().empty(); }
  size_type size() const noexcept { return items().size(); }
  const AgentReference& operator[](size_type index) const noexcept {
    return items()[index];
  }
  const AgentReference& front() const noexcept { return items().front(); }
  const AgentReference& back() const noexcept { return items().back(); }
  const_iterator begin() const noexcept { return items().begin(); }
  const_iterator end() const noexcept { return items().end(); }

 private:
  std::shared_ptr<const std::vector<AgentReference>> agents_;
};

struct CrawlDelayEntry {
  std::string raw_value;
  std::optional<std::uint32_t> seconds;
  CrawlDelayValueStatus value_status;
  AgentList group_agents;
  std::size_t line;
};

}  // namespace robotstxtbing

#endif  // ROBOTSTXTBING_METADATA_H_
