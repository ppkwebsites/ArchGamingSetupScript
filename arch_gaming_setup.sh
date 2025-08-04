#!/bin/bash

# ==============================================================================
# ENHANCED: Arch Linux Gaming Setup Script
# This version addresses the 'unprivileged_userns_clone' error for Steam,
# fixes a permissions issue when installing 'yay', and includes an option
# to automatically launch Steam upon completion. It also refactors the
# package installation logic to use pacman for official repos and yay for AUR.
# A new step has been added to enable the [multilib] repository.
# ==============================================================================

# --- Error Handling & Configuration ---
# Exit on unset variables.
set -u
# Set the user to execute commands as.
SUDO_USER=${SUDO_USER:-$(whoami)}
# Automatically enable unprivileged user namespaces for Steam and Flatpak.
AUTO_ENABLE_USERNS=true
# Automatically launch Steam when the script finishes.
AUTO_RUN_STEAM=true

# --- Logging Functions ---
log_info() { echo -e "\033[1;34m[INFO]\033[0m $1"; }
log_success() { echo -e "\033[1;32m[SUCCESS]\033[0m $1"; }
log_warn() { echo -e "\033[1;33m[WARNING]\033[0m $1"; }
log_error() {
    local message="$1"
    local suggestion="${2:-}"
    echo -e "\033[1;31m[ERROR]\033[0m $message"
    if [ -n "$suggestion" ]; then
        echo -e "    Suggestion: $suggestion"
    fi
}
log_step() { echo -e "\033[1;36m[STEP $1/$2]\033[0m $3"; }
log_separator() { echo -e "\033[1;34m-------------------------------------------------\033[0m"; }
log_header() { echo -e "\n\033[1;37;44m>>> $1 <<<\033[0m"; }

# --- Package tracking arrays ---
INSTALLED_PACKAGES=()
FAILED_PACKAGES=()
ALREADY_INSTALLED_PACKAGES=()

# ==============================================================================
# Helper function to execute a command as the non-root user.
# ==============================================================================
run_as_user() {
    if [ "$(whoami)" == "$SUDO_USER" ]; then
        "$@"
    else
        sudo -u "$SUDO_USER" "$@"
    fi
}

# ==============================================================================
# Helper function to check if a package is installed.
# ==============================================================================
is_installed() {
    local package_name=$1
    if pacman -Qs "$package_name" >/dev/null; then
        return 0
    elif command -v yay &> /dev/null && run_as_user yay -Qs "$package_name" >/dev/null; then
        return 0
    else
        return 1
    fi
}

# ==============================================================================
# Helper function to install a single package.
# This function will now prioritize pacman for official repos.
# ==============================================================================
install_package() {
    local package_name=$1
    log_info "  Checking for package '$package_name'..."

    if is_installed "$package_name"; then
        log_info "  '$package_name' is already installed."
        ALREADY_INSTALLED_PACKAGES+=("$package_name")
    else
        log_info "  '$package_name' not found. Attempting to install..."
        # First, try to install using pacman (for official packages)
        if sudo pacman -S --noconfirm --needed "$package_name"; then
            log_success "  '$package_name' installed successfully with pacman."
            INSTALLED_PACKAGES+=("$package_name")
        # If pacman fails, check if yay is installed and try to install with it (for AUR packages)
        elif command -v yay &> /dev/null && run_as_user yay -S --noconfirm --needed "$package_name"; then
            log_success "  '$package_name' installed successfully with yay."
            INSTALLED_PACKAGES+=("$package_name")
        else
            log_error "  Failed to install '$package_name'." "Check your network connection, the package name, or if it requires special steps."
            FAILED_PACKAGES+=("$package_name")
        fi
    fi
}

# --- Main Script Execution ---
log_header "Arch Linux Hyprland Gaming Setup"
log_info "Starting setup process..."
log_info "All yay commands will be executed as user: $SUDO_USER"

# --- STEP 1: Check and Install AUR Helper ---
log_step 1 8 "Checking and installing AUR helper..."

# First, check if `git` is installed, as it's required for cloning yay.
if ! command -v git &> /dev/null; then
    log_info "  Git not found. Installing it now with pacman..."
    if sudo pacman -S --noconfirm git; then
        log_success "  Git installed successfully."
    else
        log_error "  Failed to install Git." "Please install Git manually with 'sudo pacman -S git' and run the script again."
        exit 1
    fi
fi

# Now, proceed with checking and installing yay.
if ! command -v yay &> /dev/null; then
    log_info "  No AUR helper found. Installing yay..."

    # FIX: Use 'sudo' to remove the 'yay' directory in case it's owned by root
    # from a previous failed run. This must be done with root privileges.
    if [ -d "yay" ]; then
        log_warn "  'yay' directory already exists. Attempting to remove with root privileges..."
        if sudo rm -rf yay; then
            log_success "  'yay' directory removed successfully."
        else
            log_error "  Failed to remove 'yay' directory with sudo." "Please manually remove '/home/ppk/Downloads/yay' and try again."
            exit 1
        fi
    fi

    # Now, perform the rest of the installation as the non-root user
    # to avoid the makepkg permissions error.
    run_as_user bash -c "
        # Clone the yay repository and change into the directory.
        if git clone https://aur.archlinux.org/yay.git && cd yay; then
            # Run makepkg -si as the non-root user.
            if makepkg -si --noconfirm; then
                echo -e \"\033[1;32m[SUCCESS]\033[0m   Yay installed successfully.\"
                cd - > /dev/null
            else
                echo -e \"\033[1;31m[ERROR]\033[0m   Failed to install yay.\"
                echo -e \"    Suggestion: Run 'git clone https://aur.archlinux.org/yay.git && cd yay && makepkg -si' manually as a non-root user.\"
                exit 1
            fi
        else
            echo -e \"\033[1;31m[ERROR]\033[0m   Failed to clone yay repository.\"
            echo -e \"    Suggestion: Check your internet connection or if the repository is available.\"
            exit 1
        fi
    "
    # Check the exit code of the subshell.
    if [ $? -ne 0 ]; then
        log_error "  Failed to install yay via run_as_user block." "See messages above for details."
        exit 1
    fi
else
    log_info "  AUR helper (yay) is already installed."
fi
log_separator

# --- NEW STEP 2: Enable multilib repository ---
log_step 2 8 "Enabling multilib repository in /etc/pacman.conf..."
# Check if multilib is already uncommented.
if grep -q '^\[multilib\]' /etc/pacman.conf; then
    log_info "  [multilib] repository is already enabled."
else
    log_info "  Uncommenting the [multilib] repository block."
    # Use sed to uncomment the [multilib] and its Include line.
    if sudo sed -i '/^#\[multilib\]/{
        N
        s/#\[multilib\]\n#Include = \/etc\/pacman.d\/mirrorlist/\[multilib\]\nInclude = \/etc\/pacman.d\/mirrorlist/
    }' /etc/pacman.conf; then
        log_success "  [multilib] repository enabled successfully."
    else
        log_error "  Failed to uncomment [multilib] in /etc/pacman.conf." "Please manually uncomment it with a text editor."
        exit 1
    fi
fi
log_separator

# --- STEP 3: Full System Update ---
log_step 3 8 "Performing a full system update..."
log_info "  Running 'sudo pacman -Syu --noconfirm' to sync repositories and update the system..."
if sudo pacman -Syu --noconfirm; then
    log_success "  System update completed successfully."
else
    log_error "  System update failed." "Check the output above for specific errors. The script will continue, but you may have issues."
    FAILED_PACKAGES+=("System Update")
fi
log_separator

# --- STEP 4: Enabling Unprivileged User Namespaces for Steam ---
log_step 4 8 "Enabling unprivileged user namespaces..."
if [ "$AUTO_ENABLE_USERNS" = true ]; then
    if [ "$(sysctl -n kernel.unprivileged_userns_clone)" -eq 1 ]; then
        log_info "  kernel.unprivileged_userns_clone is already enabled."
    else
        log_info "  Enabling kernel.unprivileged_userns_clone."
        # Create a configuration file to make the change persistent
        if echo "kernel.unprivileged_userns_clone = 1" | sudo tee /etc/sysctl.d/99-steam.conf > /dev/null; then
            # Apply the setting immediately
            if sudo sysctl --system > /dev/null; then
                log_success "  Unprivileged user namespaces enabled successfully."
            else
                log_error "  Failed to apply sysctl changes." "Check the output above for errors."
                FAILED_PACKAGES+=("User Namespaces")
            fi
        else
            log_error "  Failed to write sysctl configuration file." "Check file permissions for /etc/sysctl.d/."
            FAILED_PACKAGES+=("User Namespaces")
        fi
    fi
else
    log_info "  Enabling unprivileged user namespaces skipped by user config."
fi
log_separator

# --- STEP 5: Detecting GPU and Installing Drivers ---
log_step 5 8 "Detecting GPU and installing drivers..."
GPU_INFO=$(lspci -v -s $(lspci | grep -i VGA | awk '{print $1}'))
log_info "  Detected GPU: $(echo "$GPU_INFO" | grep 'VGA compatible controller:')"

if [[ "$GPU_INFO" =~ "Virtio" ]]; then
    log_info "  Virtio GPU detected (virtual machine)."
    install_package vulkan-virtio
    install_package lib32-vulkan-virtio
else
    log_warn "  No Virtio GPU detected. Please ensure you have the correct drivers installed."
    log_warn "  This script is currently optimized for Virtio GPUs."
fi
log_separator

# --- STEP 6: Installing Gaming Dependencies and Platforms ---
log_step 6 8 "Installing core gaming dependencies and platforms..."
CORE_PACKAGES=(
    wine-staging
    wine-gecko
    wine-mono
    winetricks
    lib32-mesa
    vulkan-icd-loader
    lib32-vulkan-icd-loader
    steam
    lutris
    gamemode
    python-vdf
    vulkan-tools # Moved here to ensure it's installed before the check
)

for package in "${CORE_PACKAGES[@]}"; do
    install_package "$package"
done
log_separator

# --- STEP 7: Verifying Vulkan support ---
log_step 7 8 "Verifying Vulkan support..."
# The vulkan-tools package is now installed in the previous step, so we'll check it afterward.
if is_installed vulkan-tools; then
    if run_as_user vulkaninfo > /dev/null 2>&1; then
        log_success "  Vulkan support is functional."
    else
        log_error "  Vulkan support not functional." "Ensure the appropriate Vulkan driver is installed (e.g., vulkan-radeon for AMD, nvidia-utils for NVIDIA)."
        FAILED_PACKAGES+=("Vulkan Support Check")
    fi
else
    log_warn "  Vulkan tools were not found, skipping check."
fi
log_separator

# --- STEP 8: Optional Battle.net Launcher Installation ---
log_step 8 8 "Optional Software Installation"
log_info "Do you want to install the Battle.net launcher using Lutris? (y/n)"
read -r -p "Your choice: " BNET_CHOICE
BNET_CHOICE=${BNET_CHOICE:-n}

if [[ "$BNET_CHOICE" =~ ^[Yy]$ ]]; then
    log_info "  Attempting to launch Lutris..."
    # Check if Lutris is installed before trying to run it.
    if command -v lutris &> /dev/null; then
        # Launch Lutris in the background and detach it from the script's terminal
        run_as_user lutris &> /dev/null &
        log_success "  Lutris has been launched in the background."
        log_info "  Please use the Lutris application to download and install the Battle.net launcher."
    else
        log_error "  Lutris not found." "Please ensure that the 'lutris' package was installed successfully."
    fi
else
    log_info "  Battle.net launcher installation skipped."
fi
log_separator

# --- Final Summary ---
log_header "Installation Summary"
echo ""

if [ ${#INSTALLED_PACKAGES[@]} -gt 0 ]; then
    log_success "The following packages were newly installed:"
    for package in "${INSTALLED_PACKAGES[@]}"; do
        echo -e "  - $package"
    done
    echo ""
fi

if [ ${#ALREADY_INSTALLED_PACKAGES[@]} -gt 0 ]; then
    log_info "The following packages were already installed:"
    for package in "${ALREADY_INSTALLED_PACKAGES[@]}"; do
        echo -e "  - $package"
    done
    echo ""
fi

if [ ${#FAILED_PACKAGES[@]} -gt 0 ]; then
    log_error "The following installations failed:"
    for package in "${FAILED_PACKAGES[@]}"; do
        echo -e "  - $package"
    done
    echo ""
    log_warn "Please check the errors above and try installing these manually."
else
    log_success "All requested packages and checks were successful or already installed!"
fi
log_separator

log_header "Helpful Tips"
log_info "How to check if a package is installed:"
log_info "  - Use 'yay -Qs <package_name>' to see if a package is in your system."
log_info "  - Example: 'yay -Qs lutris'"
echo ""
log_info "How to install applications through Lutris:"
log_info "  - Inside Lutris, click the '+' icon at the top-left to add a game."
log_info "  - Select 'Search Lutris website for installers'."
log_info "  - Search for 'Battle.net' and follow the prompts."
log_separator

# --- Launch Steam if configured ---
if [ "$AUTO_RUN_STEAM" = true ]; then
    log_info "Launching Steam in the background..."
    # Check if Steam is installed before trying to run it
    if command -v steam &> /dev/null; then
        run_as_user steam &> /dev/null &
        log_success "Steam has been launched. The script is now finished."
    else
        log_error "Steam not found." "The script finished, but was unable to launch Steam. Please ensure it was installed successfully."
    fi
else
    log_success "Setup script finished."
fi
