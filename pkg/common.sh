# Shared by every PKGBUILD in pkg/. Each PKGBUILD sets _folder (the component folder), _replaces
# (the base-system packages it takes the place of) and, if needed, _cmake_options.
#
# The runtime dependencies are those of the base-system package being replaced, read from the
# package database when the package is built, so they always match the libraries it is built
# against.

pkgver=6.8.4
arch=('x86_64')
url='https://github.com/ChoutesOS/desktop'
license=('GPL-2.0-or-later' 'LGPL-2.0-or-later')
makedepends=('cmake' 'extra-cmake-modules' 'ninja')
options=('!debug')

_repo="$(cd "${startdir}/../.." && pwd)"

_base_depends() {
  local p
  for p in "$@"; do
    pacman -Si "${p}" 2>/dev/null | sed -n 's/^Depends On *: //p' | tr -s ' ' '\n' | grep -vx 'None'
  done | sort -u
}

_setup_relations() {
  local p
  provides=()
  conflicts=()
  # replaces lets a normal system update move an installed base-system package to this one.
  replaces=("${_replaces[@]}")
  for p in "${_replaces[@]}"; do
    provides+=("${p}=${pkgver}")
    conflicts+=("${p}")
  done
  # The usage statistics library is not used by these builds, so it is not pulled in.
  mapfile -t depends < <(_base_depends "${_replaces[@]}" | grep -vxF -f <(printf '%s\n' "${_replaces[@]}" kuserfeedback))
}

build() {
  cmake -S "${_repo}/${_folder}" -B build -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DCMAKE_INSTALL_LIBEXECDIR=lib \
    -DCMAKE_BUILD_TYPE=RelWithDebInfo \
    -DBUILD_TESTING=OFF \
    "${_cmake_options[@]}"
  cmake --build build
}

package() {
  DESTDIR="${pkgdir}" cmake --install build
}
