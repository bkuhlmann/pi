#! /usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail
IFS=$'\n\t'

export PI_TEMPLATES_ROOT="$PWD/lib/templates"
export PI_TEMP_ROOT="$PWD/tmp"

export ORANGE_DOWNLOAD_URI="https://dl.armbian.com/orangepizero3w/Trixie_vendor_minimal"
export ORANGE_CHECKSUM_URI="https://dl.armbian.com/orangepizero3w/Trixie_vendor_minimal.sha"

export RASPBERRY_DOWNLOAD_URI="https://downloads.raspberrypi.com/raspios_lite_arm64_latest"
export RASPBERRY_CHECKSUM_URI="https://downloads.raspberrypi.com/raspios_lite_arm64_latest.sha256"

export XDG_CONFIG_PI_ROOT="$XDG_CONFIG_HOME/pi"
