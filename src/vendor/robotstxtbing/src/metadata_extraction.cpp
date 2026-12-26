#include "metadata_extraction.h"

#include <cstddef>
#include <optional>
#include <string>
#include <vector>

#include "access_grouping.h"
#include "crawl_delay_value.h"
#include "directive_lexer.h"
#include "robotstxtbing/metadata.h"

namespace robotstxtbing::detail {
namespace {

robotstxtbing::AgentList agents_of(const AccessGroupingIr& ir,
                                   std::size_t group_index) {
  const AccessGroup& group = ir.groups[group_index];
  std::vector<robotstxtbing::AgentReference> agents;
  agents.reserve(group.agent_record_indices.size());
  for (const std::size_t agent_index : group.agent_record_indices) {
    const ClassifiedRecord& agent = ir.records[agent_index];
    agents.push_back({std::string(agent.value), agent.source.line});
  }
  return agents;
}

}  // namespace

std::vector<robotstxtbing::SitemapEntry> extract_sitemaps(
    const AccessGroupingIr& ir) {
  std::vector<robotstxtbing::SitemapEntry> sitemaps;
  for (const MetadataRecordReference& reference : ir.metadata_records) {
    const ClassifiedRecord& record = ir.records[reference.record_index];
    if (record.directive != DirectiveName::sitemap) {
      continue;
    }
    if (record.value.empty()) {
      continue;
    }
    sitemaps.push_back(
        {std::string(record.value), record.source.line});
  }
  return sitemaps;
}

std::vector<robotstxtbing::CrawlDelayEntry> extract_crawl_delays(
    const AccessGroupingIr& ir) {
  std::vector<robotstxtbing::CrawlDelayEntry> crawl_delays;
  // The records come in physical order, so those of one group are adjacent. All
  // of them share the group's one list.
  std::optional<std::size_t> listed_group;
  robotstxtbing::AgentList group_agents;
  for (const MetadataRecordReference& reference : ir.metadata_records) {
    const ClassifiedRecord& record = ir.records[reference.record_index];
    if (record.directive != DirectiveName::crawl_delay) {
      continue;
    }

    const CrawlDelayValue classified =
        classify_crawl_delay_value(record.value);

    if (reference.group_index != listed_group) {
      listed_group = reference.group_index;
      group_agents = agents_of(ir, *listed_group);
    }

    crawl_delays.push_back({std::string(record.value), classified.seconds,
                            classified.status, group_agents,
                            record.source.line});
  }
  return crawl_delays;
}

}  // namespace robotstxtbing::detail
