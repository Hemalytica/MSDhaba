#!/usr/bin/env bash

set -euo pipefail

flutter_version="${FLUTTER_VERSION:-3.44.6}"
flutter_install_root="${HOME}/.cache/msdhaba/flutter-${flutter_version}"
flutter_binary="${flutter_install_root}/flutter/bin/flutter"

if [[ ! -x "${flutter_binary}" ]]; then
  archive="${flutter_install_root}/flutter.tar.xz"
  mkdir -p "${flutter_install_root}"

  curl \
    --fail \
    --location \
    --retry 3 \
    --silent \
    --show-error \
    --output "${archive}" \
    "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${flutter_version}-stable.tar.xz"

  tar --extract --xz --file "${archive}" --directory "${flutter_install_root}"
  rm "${archive}"
fi

export PATH="${flutter_install_root}/flutter/bin:/usr/bin:/bin:${PATH}"

flutter config --enable-web
flutter pub get
flutter build web --release
