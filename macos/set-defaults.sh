#!/usr/bin/env bash

sudo -v || exit 1

# Close System Settings if it is open so it cannot overwrite these preferences.
osascript -e 'if application id "com.apple.systempreferences" is running then tell application id "com.apple.systempreferences" to quit'

# Set computer name (as done via System Preferences → Sharing)
function set_computer_name() {
    local name
    read -rp "What should this Mac be called? " name

    sudo scutil --set ComputerName "$name"
    sudo scutil --set HostName "$name"
    sudo scutil --set LocalHostName "$name"
    sudo defaults write /Library/Preferences/SystemConfiguration/com.apple.smb.server NetBIOSName -string "$name"
}

set_computer_name

# Set sidebar icon size to medium
defaults write NSGlobalDomain NSTableViewDefaultSizeMode -int 2

# Increase window resize speed for Cocoa applications
defaults write NSGlobalDomain NSWindowResizeTime -float 0.001

# Expand save panel by default
defaults write NSGlobalDomain NSNavPanelExpandedStateForSaveMode -bool true

# Save to disk (not to iCloud) by default
defaults write NSGlobalDomain NSDocumentSaveNewDocumentsToCloud -bool false

# Set the per-user Launch Services preference for download quarantine.
defaults write com.apple.LaunchServices LSQuarantine -bool false

# Reveal IP address, hostname, OS version, etc. when clicking the clock
# in the login window
sudo defaults write /Library/Preferences/com.apple.loginwindow AdminHostInfo -string HostName

# Disable smart quotes as they’re annoying when typing code
defaults write NSGlobalDomain NSAutomaticQuoteSubstitutionEnabled -bool false

set -e

# Replace the default Command–Space binding for Spotlight Search (hotkey 64) with Option–Space.
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 64 '
<dict>
    <key>enabled</key>
    <true/>
    <key>value</key>
    <dict>
        <key>parameters</key>
        <array>
            <integer>32</integer>
            <integer>49</integer>
            <integer>524288</integer>
        </array>
        <key>type</key>
        <string>standard</string>
    </dict>
</dict>'

# Reload the shortcut in the current login session.
if ! /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u; then
    printf 'Spotlight shortcut saved. Sign out and back in to apply it.\n' >&2
fi

sudo systemsetup -settimezone America/Chicago

# Keep the server awake on AC power while allowing the display to sleep.
sudo pmset -c sleep 0

# Keep a dedicated MacBook server awake when the lid is closed. This system
# setting also applies on battery, unlike the AC idle-sleep setting above.
battery_status=$(LC_ALL=C pmset -g batt)
if [[ "$battery_status" == *InternalBattery* ]]; then
    sudo pmset -a disablesleep 1
fi

# Desktop Macs can typically restart automatically after losing power.
power_capabilities=$(LC_ALL=C pmset -g cap)
if grep -Eq '^[[:space:]]*autorestart[[:space:]]*$' <<< "$power_capabilities"; then
    sudo pmset -c autorestart 1
else
    printf 'Automatic restart after power loss is unavailable on this Mac.\n'
fi

###############################################################################
# Finder                                                                      #
###############################################################################

# Set home directory as the default location for new Finder windows
defaults write com.apple.finder NewWindowTarget -string "PfHm"

# Hide icons for hard drives, servers, and removable media on the desktop
defaults write com.apple.finder ShowExternalHardDrivesOnDesktop -bool false
defaults write com.apple.finder ShowHardDrivesOnDesktop -bool false
defaults write com.apple.finder ShowMountedServersOnDesktop -bool false
defaults write com.apple.finder ShowRemovableMediaOnDesktop -bool false

# Display full POSIX path as Finder window title
defaults write com.apple.finder _FXShowPosixPathInTitle -bool true

# When performing a search, search the current folder by default
defaults write com.apple.finder FXDefaultSearchScope -string "SCcf"

# Disable the warning when changing a file extension
defaults write com.apple.finder FXEnableExtensionChangeWarning -bool false

# Avoid using .DS_Store files on network volumes and writing them to USB drives
defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true
defaults write com.apple.desktopservices DSDontWriteUSBStores -bool true

# Use List view by default
defaults write com.apple.finder FXPreferredViewStyle -string "Nlsv"

# Disable the warning before emptying the Trash
defaults write com.apple.finder WarnOnEmptyTrash -bool false

# Show the ~/Library folder
chflags nohidden "$HOME/Library"

# Expand the following File Info panes:
# “General”, “Open with”, and “Sharing & Permissions”
defaults write com.apple.finder FXInfoPanesExpanded -dict-add \
	General -bool true \
	OpenWith -bool true \
	Privileges -bool true

# Show hidden files by default
defaults write com.apple.finder AppleShowAllFiles -bool true

# Show all filename extensions
defaults write NSGlobalDomain AppleShowAllExtensions -bool true

# Show path bar
defaults write com.apple.finder ShowPathbar -bool true

# Show available disk space in the Finder status bar.
defaults write com.apple.finder ShowStatusBar -bool true

# Update nested settings through defaults so Finder sees the changes.
(
    finder_plist=$(mktemp)
    trap 'unlink "$finder_plist"' EXIT
    defaults export com.apple.finder "$finder_plist"

    for view in DesktopViewSettings FK_StandardViewSettings StandardViewSettings; do
        grid_key=":$view:IconViewSettings:arrangeBy"
        /usr/libexec/PlistBuddy -c "Set $grid_key grid" "$finder_plist" 2>/dev/null ||
            /usr/libexec/PlistBuddy -c "Add $grid_key string grid" "$finder_plist"
    done

    defaults import com.apple.finder "$finder_plist"
)

###############################################################################
# Desktop & Dock                                                              #
###############################################################################

# Hide widgets on the desktop and in Stage Manager.
defaults write com.apple.WindowManager StandardHideWidgets -bool true
defaults write com.apple.WindowManager StageManagerHideWidgets -bool true

# Prevent applications from bouncing in Dock
defaults write com.apple.dock no-bouncing -bool true

# Set the icon size of Dock items to 72 pixels
defaults write com.apple.dock tilesize -int 72

# Hide indicator lights for open applications in the Dock
defaults write com.apple.dock show-process-indicators -bool false

# Show only open applications in the Dock
defaults write com.apple.dock static-only -bool true

# Don’t automatically rearrange Spaces based on most recent use
defaults write com.apple.dock mru-spaces -bool false

# Make Dock icons of hidden applications translucent
defaults write com.apple.dock showhidden -bool true

# Automatically hide and show the Dock
defaults write com.apple.dock autohide -bool true

# Don’t show recent applications in Dock
defaults write com.apple.dock show-recents -bool false

###############################################################################
# Software updates                                                            #
###############################################################################

# Enable automatic checks, background downloads, and system data and security updates.
sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticCheckEnabled -bool true
sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticDownload -bool true
sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate ConfigDataInstall -bool true
sudo defaults write /Library/Preferences/com.apple.SoftwareUpdate CriticalUpdateInstall -bool true

###############################################################################
# Photos                                                                      #
###############################################################################

# Prevent Photos from opening automatically when devices are plugged in
defaults -currentHost write com.apple.ImageCapture disableHotPlug -bool true

###############################################################################
# Reload affected apps                                                        #
###############################################################################

# Restart Finder, Dock, and the Image Capture agent for this account.
killall -q -u "$(id -un)" Finder Dock icdd || true

printf 'macOS server settings applied.\n'
