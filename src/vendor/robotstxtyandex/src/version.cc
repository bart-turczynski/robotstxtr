#include "robotstxtyandex/version.h"

namespace robotstxtyandex {

Version version() noexcept { return Version{0, 6, 0, "0.6.0"}; }

CompatibilityProfileIdentity compatibility_profile_identity() noexcept {
  return CompatibilityProfileIdentity{
      "0.6.0",
      "yandex-0.4.0",
      "d2a7221856e920c2e7a5f4c8f3c351de63a01d98",
      "1273056693f01011f7d051f2101fb4e9d63a0e406b5852ba596f246e755955e7",
      "d2a7221856e920c2e7a5f4c8f3c351de63a01d98",
  };
}

}  // namespace robotstxtyandex
