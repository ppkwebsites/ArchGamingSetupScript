Arch Linux Gaming Setup Script
This script is an enhanced setup tool designed to automate the configuration of an Arch Linux system for gaming. It installs essential software, drivers, and platforms like Steam and Lutris, with a focus on fixing common issues and providing a smooth experience, particularly for gaming in a virtualized environment with a Virtio GPU.

Features
Automated AUR Helper Installation: Checks for and installs yay if it's not present, handling common permission errors.

Enables [multilib] Repository: Automatically uncomment the [multilib] repository in pacman.conf to enable 32-bit package support.

System Update: Performs a full system update (pacman -Syu) to ensure all packages are up to date.

Fixes Steam Errors: Automatically enables unprivileged user namespaces to prevent the unprivileged_userns_clone error with Steam.

GPU Detection & Driver Installation: Installs Virtio Vulkan drivers if a Virtio GPU is detected, which is ideal for virtualized environments.

Core Gaming Package Installation: Installs a list of essential packages, including wine-staging, winetricks, lib32-mesa, steam, lutris, and gamemode.

Vulkan Support Verification: Checks if Vulkan is functioning correctly after driver installation.

Optional Battle.net Installation: Prompts the user to automatically launch Lutris to install the Battle.net launcher.

Optional Steam Launch: Can be configured to automatically launch Steam in the background upon completion.

Robust Logging: Provides clear, color-coded output for each step of the process, including success, warning, and error messages.

Prerequisites
A fresh or existing Arch Linux installation.

sudo privileges. The script will execute most commands with sudo or as the non-root user as appropriate.

An active internet connection.

Configuration
You can adjust the following variables at the top of the script to change its behavior:

# Automatically enable unprivileged user namespaces for Steam and Flatpak.
AUTO_ENABLE_USERNS=true
# Automatically launch Steam when the script finishes.
AUTO_RUN_STEAM=true

How to Use
Download the script:

git clone [your_repo_url]
cd [your_repo_name]

Make it executable:

chmod +x arch_gaming_setup.sh

Run the script:

sudo ./arch_gaming_setup.sh

You will be prompted for your sudo password to perform system-level installations.

Troubleshooting and Tips
Failed Installations: If a package fails to install, the script will log an error. You can try installing it manually using yay -S <package_name> or sudo pacman -S <package_name>.

"yay not found" after running: If the script fails during the yay installation, it may be due to a permissions issue. Try removing the yay directory manually from your home folder and running the script again.

How to check if a package is installed: Use the command yay -Qs <package_name>. For example, yay -Qs lutris.

Lutris tips: To install applications like Battle.net, open Lutris, click the + icon, and select "Search Lutris website for installers."
