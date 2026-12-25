#include "robotstxtyandex/version.h"

namespace robotstxtyandex {

Version version() noexcept { return Version{0, 5, 0, "0.5.0"}; }

CompatibilityProfileIdentity compatibility_profile_identity() noexcept {
  return CompatibilityProfileIdentity{
      "0.5.0",
      "yandex-0.3.0",
      "5bac00f0de608d06e3c1f08728036daae4698ea6",
      "ef8126eee5aab9f9f74ca1a817c90a3c07ce8c20dfacbebd976f418174c4ffc1",
      "5bac00f0de608d06e3c1f08728036daae4698ea6",
  };
}

}  // namespace robotstxtyandex
