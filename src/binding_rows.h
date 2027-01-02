// The order in which the Yandex and Bing bindings take a batch's rows (#149):
// yandex_matcher_binding.cpp and bing_binding.cpp. Like binding_bytes.h it is
// the package's own glue, header-only, and holds no engine logic.
//
// The rows of one body and one crawler are taken together, so one prepared
// matcher at a time serves them all: a caller chooses the number of crawlers,
// and each matcher needs memory in step with its file.

#ifndef ROBOTSTXTR_BINDING_ROWS_H_
#define ROBOTSTXTR_BINDING_ROWS_H_

#include <algorithm>
#include <cstddef>
#include <functional>
#include <numeric>
#include <vector>

#include <cpp11.hpp>

namespace robotstxtr_binding {

struct BatchRows {
  std::vector<std::size_t> body;  // per row, its body's 0-based index
  // Per row, its crawler's name. R keeps equal strings once, so the address
  // tells crawlers apart.
  std::vector<SEXP> agent;
  // The rows, those of one body and one crawler together. How the crawlers of
  // a body follow each other changes from call to call, so a result is written
  // by row number, never in this order.
  std::vector<std::size_t> order;

  bool same_matcher(std::size_t x, std::size_t y) const {
    return body[x] == body[y] && agent[x] == agent[y];
  }
};

// `ids` and `agents` have one element per row; `ids` counts bodies from 1.
inline BatchRows batch_rows(const cpp11::integers& ids,
                            const cpp11::strings& agents, R_xlen_t n_bodies) {
  const R_xlen_t n_rows = ids.size();
  BatchRows rows;
  rows.body.resize(static_cast<std::size_t>(n_rows));
  rows.agent.resize(static_cast<std::size_t>(n_rows));
  rows.order.resize(static_cast<std::size_t>(n_rows));
  for (R_xlen_t r = 0; r < n_rows; ++r) {
    const int idx1 = ids[r];
    if (idx1 < 1 || static_cast<R_xlen_t>(idx1) > n_bodies) {
      cpp11::stop("body index out of range");
    }
    rows.body[static_cast<std::size_t>(r)] = static_cast<std::size_t>(idx1 - 1);
    rows.agent[static_cast<std::size_t>(r)] = static_cast<SEXP>(agents[r]);
  }
  std::iota(rows.order.begin(), rows.order.end(), std::size_t{0});
  std::stable_sort(
      rows.order.begin(), rows.order.end(),
      [&rows](std::size_t x, std::size_t y) {
        return rows.body[x] != rows.body[y]
                   ? rows.body[x] < rows.body[y]
                   : std::less<SEXP>()(rows.agent[x], rows.agent[y]);
      });
  return rows;
}

}  // namespace robotstxtr_binding

#endif  // ROBOTSTXTR_BINDING_ROWS_H_
