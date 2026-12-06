#include "robotstxtyandex/version.h"

namespace robotstxtyandex {

Version version() noexcept { return Version{0, 3, 0, "0.3.0"}; }

CompatibilityProfileIdentity compatibility_profile_identity() noexcept {
  return CompatibilityProfileIdentity{
      "0.3.0",
      "yandex-0.2.0",
      "c6c942c1d82df592b0840afe047069bd0e47c646",
      "049f43f283e3f8bd9d339cfcdc4df7da98d21e7be39a86e153073b610abff4b3",
      "c6c942c1d82df592b0840afe047069bd0e47c646",
  };
}

}  // namespace robotstxtyandex
