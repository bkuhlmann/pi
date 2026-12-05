#! /usr/bin/env bash

# Label: Create Orange Profile
# Description: Create new XDG profile configuration.
create_orange_profile() {
  local name="pi"
  local locale="en_US"
  local country="US"
  local time_zone="America/Denver"
  local network_ssid=""
  local network_password=""
  local root_password=""
  local user_full_name="Pi"
  local user_name="pi"
  local user_password="unknown"
  local user_shell="bash"
  local template_path="$PI_TEMPLATES_ROOT/orange/profile.txt"

  printf "%s\n\n" "Let's create your profile!"

  read -r -p "Enter your profile/host name (i.e. o-zero): " name
  read -r -p "Enter your local (i.e. $locale): " locale
  read -r -p "Enter your country (i.e. $country): " country
  read -r -p "Enter your time zone (i.e. $time_zone): " time_zone
  read -r -s -p "Enter your network SSID: " network_ssid
  printf "\n"
  read -r -s -p "Enter your network password: " network_password
  printf "\n"
  read -r -s -p "Enter your root password: " root_password
  printf "\n"
  read -r -p "Enter your user full name (i.e. $user_full_name): " user_full_name
  read -r -p "Enter your user name (i.e. $user_name): " user_name
  read -r -s -p "Enter your user password: " user_password
  printf "\n"
  read -r -p "Enter your user shell (i.e. bash or zsh): " user_shell

  unlock_configuration
  mkdir -p "$XDG_CONFIG_PI_ROOT/profiles"

  xdg_path="$XDG_CONFIG_PI_ROOT/profiles/$name.txt"

  LOCALE="$locale" \
  COUNTRY="$country" \
  TIME_ZONE="$time_zone" \
  NETWORK_SSID="$network_ssid" \
  NETWORK_PASSWORD="$network_password" \
  ROOT_PASSWORD="$root_password" \
  USER_FULL_NAME="$user_full_name" \
  USER_NAME="$user_name" \
  USER_PASSWORD="$user_password" \
  USER_SHELL="$user_shell" \
  envsubst '$LOCALE $COUNTRY $TIME_ZONE $NETWORK_SSID $NETWORK_PASSWORD $ROOT_PASSWORD $USER_FULL_NAME $USER_NAME $USER_PASSWORD $USER_SHELL' \
           < "$template_path" > "$xdg_path"

  lock_configuration

  printf "\n%s\n" "Created: $xdg_path"
  printf "%s\n" "Feel free to edit the above to personalize further."
}

# Label: Setup Orange Pi
# Description: Formats and sets up micro SSD for booting a Orange Pi device.
setup_orange_pi() {
  local disk_number=""

  setup_temp_root

  printf "%s\n" "Downloading and decompressing image..."

  download=$(
    curl --location \
         --progress-bar \
         --retry 3 \
         --retry-all-errors \
         --retry-max-time 10 \
         --fail \
         --remove-on-error \
         --remote-name \
         --remote-header-name \
         --output-dir "$PI_TEMP_ROOT" \
         --write-out '%{filename_effective}' \
         "$ORANGE_DOWNLOAD_URI"
  )

  curl --location \
       --silent \
       --retry 3 \
       --retry-all-errors \
       --retry-max-time 10 \
       --fail \
       --remove-on-error \
       --remote-name \
       --remote-header-name \
       --output-dir "$PI_TEMP_ROOT" \
       "$ORANGE_CHECKSUM_URI"

  (
    cd "$PI_TEMP_ROOT"
    printf "\n%s\n" "Checking operating system integrity..."
    sha256sum --strict --check "$download.sha"
    xz --decompress --keep "$download"
  )

  printf "\n%s\n\n" "Found the following external disks:"
  diskutil list external

  while ! [[ "$disk_number" =~ ^[0-9]+$ ]]; do
    read -r -p "Enter your disk number (i.e. 1, 2, 3) for /dev/disk to format: " disk_number
  done

  if [[ -z "$disk_number" ]]; then
    printf "%s\n" "ERROR: Invalid disk number."
    exit 1
  fi

  disk="/dev/disk${disk_number}"
  partition="${disk}s1"

  printf "\n%s\n" "Formatting Disk ${disk_number}..."
  diskutil unmountDisk "$disk"
  sudo dd if="${download%.*}" of="$disk" bs=4m status=progress

  check_and_unlock_configuration

  printf "\n%s\n\n" "Select a profile to add to your image:"

  select profile_path in "$XDG_CONFIG_PI_ROOT"/profiles/*; do
    if [[ -n $profile_path ]]; then
      printf "\n"
      break
    else
      printf "%s\n" "ERROR: Invalid selection."
      exit 1
    fi
  done

  printf "\n%s\n" "Applying configuration..."

  sudo e2cp -O 0 -G 0 -P 600 -v "$profile_path" "$partition:/root/.not_logged_in_yet"
  sudo e2cp -O 0 -G 0 -P 600 -v "$(scripts_path booters/orange.sh)" \
                                "$partition:/root/provisioning.sh"

  installers=()
  uniqueify_files "$XDG_CONFIG_PI_ROOT/scripts/installers" "$PWD/lib/scripts/installers" installers

  sudo e2mkdir -O 0 -G 0 -P 0755 -v "$partition:/etc/skel/installers"

  for installer in "${installers[@]}"; do
    path="$(scripts_path "installers/$installer")"
    sudo e2cp -O 0 -G 0 -P 0755 -v "${path}" "$partition:/etc/skel/installers/$installer"
  done

  profile_name=$(get_basename "$profile_path")
  hostname_path="${PI_TEMP_ROOT}/hostname.txt"

  printf "%s\n" "$profile_name" > "${hostname_path}"
  sudo e2cp -O 0 -G 0 -P 644 -v "${hostname_path}" "$partition:/etc/hostname"

  lock_configuration

  printf "\n%s\n" "Select your public key to include ('q' to quit):"

  select ssh_path in "$HOME"/.ssh/*.pub; do
    if [[ -n $ssh_path ]]; then
      sudo e2mkdir -O 0 -G 0 -P 700 -v "$partition:/etc/skel/.ssh"
      sudo e2cp -O 0 -G 0 -P 600 -v "$ssh_path" "$partition:/etc/skel/.ssh/authorized_keys"
      break
    else
      printf "%s\n" "SSH configuration skipped."
      break
    fi
  done

  printf "\n%s\n" "Profile installed: $profile_name"
  diskutil eject "$disk"
  printf "\n%s\n" "Setup Complete! You can remove your SSD drive."
}
