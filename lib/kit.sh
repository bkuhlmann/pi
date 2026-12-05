#! /usr/bin/env bash

# Label: Check Age Key
# Description: Check for Age key existence and setup if desired.
check_age_key() {
  if [[ ! -r "$XDG_CONFIG_AGE_KEY_PATH" ]]; then
    read -r -p "Age key doesn't exist. Would you like to create one? ('q' to quit): " choice
    printf "\n"

    if [[ "$choice" != "q" ]]; then
      create_age_key
    else
      printf "%s\n" "Age key creation aborted."
      exit 1
    fi
  fi
}

# Label: Create Age Key
# Description: Create private and public key.
create_age_key() {
  mkdir -p "$XDG_CONFIG_AGE_ROOT" && chmod 700 "$XDG_CONFIG_AGE_ROOT"
  age-keygen --output "$XDG_CONFIG_AGE_KEY_PATH"

  printf "%s\n" "Age key created: $XDG_CONFIG_AGE_KEY_PATH."
}

# Label: Age Public Key
# Description: Answer public key.
age_public_key() {
  local content

  content="$(awk '/^# public key:/ { print $4; exit }' "$XDG_CONFIG_AGE_KEY_PATH")"

  printf "%s" "$content"
}

# Label: Check and Unlock Configuration
# Description: Checks and unlocks XDG configuration store.
check_and_unlock_configuration() {
  if [[ ! -f "$XDG_CONFIG_PI_VAULT_PATH.age" ]]; then
    printf "%s\n" "ERROR: No XDG configuration found, please create one."
    exit 1
  fi

  unlock_configuration
}

# Label: Unlock Configuration
# Description: Decrypts and decompresses XDG configuration store.
unlock_configuration() {
  local compressed_path="$XDG_CONFIG_PI_VAULT_PATH"
  local aged_path="$compressed_path.age"

  if [[ ! -f "$aged_path" ]]; then
    printf "%s\n" "XDG configuration unlocked."
    return
  fi

  (
    cd "$XDG_CONFIG_PI_ROOT"

    if [[ -f "$aged_path" ]]; then
      age --decrypt \
          --identity "$XDG_CONFIG_AGE_KEY_PATH" \
          --output "$compressed_path" \
          "$aged_path" \
          && rm -f "$aged_path" \
          && tar --extract --bzip2 --file "$compressed_path" \
          && rm "$compressed_path" \
          && printf "%s\n" "XDG configuration unlocked."

    else
      printf "%s\n" "ERROR: Unable to find XDG configuration vault: $aged_path. "
      printf "%s" "Please create a configuration first."
      exit 1
    fi
  )
}

# Label: Lock Configuration
# Description: Compresses and encrypts XDG configuration store.
lock_configuration() {
  local compressed_path="$XDG_CONFIG_PI_VAULT_PATH"
  local aged_path="$compressed_path.age"
  local file

  file="$(get_file "$compressed_path")"

  if ! has_files "$XDG_CONFIG_PI_ROOT"; then
    printf "%s\n" "ERROR: No XDG configuration found, please create one."
    exit 1
  fi

  if [[ -f "$aged_path" ]]; then
    printf "%s\n" "XDG configuration locked."
    return
  fi

  check_age_key

  (
    cd "$XDG_CONFIG_PI_ROOT"

    tar --create \
        --bzip2 \
        --preserve-permissions \
        --exclude="$file" \
        --file "$compressed_path" \
        . \
        && bzip2 --test "$compressed_path" \
        && tar --list --file "$compressed_path" > /dev/null \
        && find . -mindepth 1 -maxdepth 1 ! -name "$file" -exec rm -rf -- {} + \
        && age --recipient "$(age_public_key)" --output "$aged_path" "$compressed_path" \
        && rm -f "$compressed_path" \
        && printf "%s\n" "XDG configuration locked."
  )
}

# Label: Check for Files
# Description: Checks if directory exists and has files.
# Parameters: $1 (required): The root path.
has_files() {
  local root="$1"

  [ -d "$root" ] || return 1
  [ -n "$(find "$root" -mindepth 1 -type f -print -quit 2>/dev/null)" ]
}

# Label: Create Configuration
# Description: Create a new XDG configuration using your default editor.
create_configuration() {
  local path="$XDG_CONFIG_PI_ROOT"

  unlock_configuration

  if has_files "$XDG_CONFIG_PI_ROOT"; then
    printf "\n%s\n" "Please select the directory to create your configuration in ('q' to quit):"

    select path in "$XDG_CONFIG_PI_ROOT"/* "$XDG_CONFIG_PI_ROOT"; do
      if [[ -n $path ]]; then
        break
      else
        break
      fi
    done

    if [[ -z "$path" ]]; then
      lock_configuration
      exit
    fi

    printf "\n"
  fi

  read -r -p "Please supply the file name, with relative path (if any), to create ('q' to quit): " name

  if [[ "$name" == "q" ]]; then
    lock_configuration
    exit
  fi

  path="$path/$name"
  mkdir -p "$(dirname "$path")"

  printf "%s\n" "Editing: $path..."
  $EDITOR "$WAIT" "$path"

  lock_configuration
}

# Label: Edit Configuration
# Description: Edits a XDG configuration using your default editor.
edit_configuration() {
  local path=""
  local files=()

  check_and_unlock_configuration

  if ! has_files "$XDG_CONFIG_PI_ROOT"; then
    printf "%s\n" "No configurations found."
    lock_configuration
    exit
  fi

  while IFS= read -r file; do
    files+=("$file")
  done < <(find "$XDG_CONFIG_PI_ROOT" -type f -print | sort)

  printf "\n%s\n" "Please select your desired Pi configuration to edit ('q' to quit):"

  select path in "${files[@]}"; do
    if [[ -n $path ]]; then
      printf "\n%s\n" "Editing: $path..."
      "$EDITOR" "$WAIT" "$path"
      break
    else
      break
    fi
  done

  lock_configuration
}

# Label: View Configuration
# Description: Prints XDG configuration files.
view_configuration() {
  check_and_unlock_configuration

  if has_files "$XDG_CONFIG_PI_ROOT"; then
    printf "\n%s\n" "You have the following configurations:"

    find "$XDG_CONFIG_PI_ROOT" -type f -print0 | sort -z | while IFS= read -r -d '' file; do
      printf " %s\n" "$file"
    done

    printf "\n"
  else
    printf "%s\n" "No configurations found."
  fi

  lock_configuration
}

# Label: Delete Configuration
# Description: Deletes an existing XDG configuration.
delete_configuration() {
  local path=""
  local files=()

  check_and_unlock_configuration

  if ! has_files "$XDG_CONFIG_PI_ROOT"; then
    printf "%s\n" "No configurations found."
    lock_configuration
    exit
  fi

  while IFS= read -r file; do
    files+=("$file")
  done < <(find "$XDG_CONFIG_PI_ROOT" -type f -print | sort)

  printf "\n%s\n\n" "Please select the configuration to delete ('q' to quit):"

  select path in "${files[@]}"; do
    if [[ -n $path ]]; then
      printf "\n"
      rm -i "$path"
      break
    else
      break
    fi
  done

  if [[ -z "$path" ]]; then
    lock_configuration
    exit
  fi

  if [[ -e "$path" ]]; then
    printf "%s\n" "Skipped: $path."
  else
    printf "%s\n" "Deleted: $path"
  fi

  lock_configuration
}

# Label: Select Configuration
# Description: Answers selection from a list of XDG configuration choices.
# Parameters: $1 (required): Relative path in XDG root.
select_configuration() {
  local relative_path="$1"

  select xdg_path in "$XDG_CONFIG_PI_ROOT/$relative_path"/*; do
    if [[ -n $xdg_path ]]; then
      break
    else
      printf "%s\n" "ERROR: Invalid selection."
      exit 1
    fi
  done

  printf "%s" "$xdg_path"
}

# Label: Eject Drive
# Description: Ejects (unmounts) micro SSD drive.
eject_drive() {
  local disk_number=""

  printf "\n%s\n\n" "Found the following external disks:"
  diskutil list external

  while ! [[ "$disk_number" =~ ^[0-9]+$ ]]; do
    read -r -p "Enter your disk number (i.e. 1, 2, 3) for /dev/disk to eject: " disk_number
  done

  if [[ -z "$disk_number" ]]; then
    printf "%s\n" "ERROR: Invalid disk number."
    exit 1
  fi

  diskutil eject "/dev/disk${disk_number}"
  printf "\n%s\n" "It's safe to remove your SSD drive now."
}

# Label: Open Configuration
# Description: Opens entire XDG configuration in default editor.
open_configuration() {
  local root="$XDG_CONFIG_HOME/pi"

  check_and_unlock_configuration

  printf "%s\n" "Opening: $root..."
  $EDITOR "$root"

  read -r -p "Hit enter to continue "
  lock_configuration
}

# Label: Get File
# Description: Answers file name with extension.
# Parameters: $1 (required): The path.
get_file() {
  path="${1##*/}"
  printf "%s" "$path"
}

# Label: Get Basename
# Description: Answers file basename.
# Parameters: $1 (required): The path.
get_basename() {
  file="$(get_file "$1")"
  printf "%s" "${file%.*}"
}

# Label: Uniqueify Files
# Description: Builds list of unique files from two different root directories.
# Parameters: $1 (required): User path, $2 (required): Project path.
uniqueify_files() {
  local -r user_root="$1"
  local -r project_root="$2"
  local -n __files="$3"

  declare -A __seen=()
  __files=()

  for __file in "$user_root"/* "$project_root"/*; do
    [[ -f $__file ]] || continue
    __name=${__file##*/}
    [[ -n ${__seen[$__name]+x} ]] && continue
    __seen[$__name]=1
    __files+=("$__name")
  done
}

# Label: Scripts Path
# Description: Dynamically builds path to scripts.
# Parameters: $1 (required): The relative path.
scripts_path() {
  local relative_path="$1"
  local user_path="$XDG_CONFIG_PI_ROOT/scripts/$relative_path"
  local project_path="$PWD/lib/scripts/$relative_path"

  if [[ -r "$user_path" ]]; then
    printf "%s" "$user_path"
  else
    printf "%s" "$project_path"
  fi
}

# Label: Setup Drive
# Description: Formats and sets up micro SSD for booting a Pi device.
setup_drive() {
  while true; do
    if [[ $# == 0 ]]; then
      printf "\nPlease select your operating system:\n"
      printf "  o: Orange Pi\n"
      printf "  r: Raspberry Pi\n"
      printf "  q: Quit/Exit\n\n"
      read -r -p "Enter selection: " response
      printf "\n"
      process_drive_option "$response"
    else
      process_drive_option "$1"
    fi
    break
  done
}

# Label: Download
# Description: Download a file.
# Parameters: $1 (required): The URI to download.
download() {
  local uri="$1"

  name=$(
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
         "$uri"
  )

  printf "%s" "$name"
}

# Label: Process Run Option
# Description: Executes selected option.
# Parameters: $1 (required): The option number.
process_run_option() {
  case $1 in
    's')
      setup_drive;;
    'op')
      create_orange_profile;;
    'rp')
      create_raspberry_profile;;
    'rn')
      create_raspberry_network;;
    'c')
      create_configuration;;
    'e')
      edit_configuration;;
    'v')
      view_configuration;;
    'o')
      open_configuration;;
    'd')
      delete_configuration;;
    'l')
      lock_configuration;;
    'u')
      unlock_configuration;;
    'E')
      eject_drive;;
    'q');;
    *)
      printf "ERROR: Invalid option.\n";;
  esac
}

# Label: Process Drive Option
# Description: Sets up drive based on user selection.
process_drive_option() {
  case $1 in
    'o')
      setup_orange_pi;;
    'r')
      setup_raspberry_pi;;
    'q');;
    *)
      printf "ERROR: Invalid option.\n";;
  esac
}

# Label: Setup Temporary Root
# Description: Cleans and makes temporary root directory.
setup_temp_root() {
  rm -rf "$PI_TEMP_ROOT"
  mkdir "$PI_TEMP_ROOT"
}
