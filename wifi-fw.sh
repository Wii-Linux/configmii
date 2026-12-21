#!/bin/sh

if [ -f ../util-dialog.sh ]; then
	. ../util-dialog.sh
elif [ -f ../common-util-scripts/util-dialog.sh ]; then
	. ../common-util-scripts/util-dialog.sh
else
	echo "failed to load util-dialog.sh"
	exit 1
fi

# FIXME: should go in CDU
info_autoclose() {
	dialog $DIALOG_COMMON \
		--backtitle "$BACKTITLE" \
		--title "$1" \
		--infobox "$2" \
		"$3" "$4" # height, width -- 0, 0 is ugly.
}

while true; do
	bcm_fw_installed="No"
	openfwwf_installed="No"
	if [ -f /lib/firmware/b43/ucode5.fw ]; then
		bcm_fw_installed="Yes"
	elif [ -f /lib/firmware/b43.bak/ucode5.fw ]; then
		bcm_fw_installed="Yes (inactive)"
	fi
	if [ -f /lib/firmware/b43-open/ucode5.fw ]; then
		if [ "$bcm_fw_installed" = "Yes" ]; then
			openfwwf_installed="Yes (inactive)"
		else
			openfwwf_installed="Yes"
		fi
	elif [ -f /lib/firmware/b43-open.bak/ucode5.fw ]; then
		openfwwf_installed="Yes (inactive)"
	fi

	menu "WiFi Firmware Settings" \
	"OK" "Cancel" \
	"Current firmware installation status:\nOpenFWWF: $openfwwf_installed\nProprietary Broadcom FW: $bcm_fw_installed\n\nSelect an option:" \
	"1" "Enable proprietary Broadcom firmware" \
	"2" "Enable OpenFWWF firmware" \
	"3" "Install proprietary Broadcom firmware" \
	"4" "Help"

	case $? in
		1)
			if [ "$bcm_fw_installed" = "Yes" ]; then
				info "Warning" "Proprietary Broadcom firmware already enabled, nothing to do!" 15 40
			elif [ "$bcm_fw_installed" = "No" ]; then
				info "Warning" "Proprietary Broadcom firmware not yet installed; install it first!" 15 40
			elif [ "$bcm_fw_installed" = "Yes (inactive)" ]; then
				if [ "$openfwwf_installed" = "Yes" ]; then
					if ! yesno "Question" "The OpenFWWF firmware is currently enabled.  Disable it to enable the proprietary Broadcom firmware?" 15 40; then
						continue
					fi

					mv /lib/firmware/b43-open /lib/firmware/b43-open.bak
				fi

				mv /lib/firmware/b43.bak /lib/firmware/b43
				if [ -f /lib/firmware/b43-open/ucode5.fw ]; then
					mv /lib/firmware/b43-open /lib/firmware/b43-open.bak
				fi

				# disable QoS or else it's not at all stable
				echo "options b43 qos=0" > /etc/modprobe.d/b43.conf

				info_autoclose "Please wait" "Done!  Reloading Wi-Fi config, please wait..." 15 40
				rmmod b43
				modprobe b43
			fi
			;;
		2)
			if [ "$openfwwf_installed" = "Yes" ]; then
				info "Warning" "OpenFWWF already enabled, nothing to do!" 15 40
			elif [ "$openfwwf_installed" = "No" ]; then
				info "Warning" "OpenFWWF not installed??" 15 40
			elif [ "$openfwwf_installed" = "Yes (inactive)" ]; then
				if [ "$bcm_fw_installed" = "Yes" ]; then
					if ! yesno "Question" "The proprietary Broadcom firmware is currently enabled.  Disable it to enable OpenFWWF?" 15 40; then
						continue
					fi
					mv /lib/firmware/b43 /lib/firmware/b43.bak
				fi

				if [ -f /lib/firmware/b43-open.bak/ucode5.fw ]; then
					mv /lib/firmware/b43-open.bak /lib/firmware/b43-open
				fi

				if [ -f /etc/modprobe.d/b43.conf ]; then
					rm /etc/modprobe.d/b43.conf
				fi

				info_autoclose "Please wait" "Done!  Reloading Wi-Fi config, please wait..." 15 40
				rmmod b43
				modprobe b43
			fi
			;;
		3)
			if [ "$bcm_fw_installed" = "Yes" ]; then
				info "Warning" "Proprietary Broadcom firmware already installed and enabled, nothing to do!" 15 40
			elif [ "$bcm_fw_installed" = "Yes (inactive)" ]; then
				info "Warning" "Proprietary Broadcom firmware already installed, but not enabled!" 15 40
			elif [ "$bcm_fw_installed" = "No" ]; then
				if [ "$openfwwf_installed" = "Yes" ]; then
					if ! yesno "Question" "The OpenFWWF firmware is currently enabled.  Disable it to install the proprietary Broadcom firmware?" 15 40; then
						continue
					fi

					mv /lib/firmware/b43-open /lib/firmware/b43-open.bak
				fi

				if [ -d /lib/firmware/b43.bak ]; then
					mv /lib/firmware/b43.bak /lib/firmware/b43
				fi

				if [ ! -d /lib/firmware/b43 ]; then
					install -d /lib/firmware/b43
				fi

				if [ -f /lib/firmware/b43-open/ucode5.fw ]; then
					mv /lib/firmware/b43-open /lib/firmware/b43-open.bak
				fi

				pacmanWrapper() { #mostly copied from de-installer.sh
					script -c "pacman --needed -S $*; echo \$? > /tmp/pacman-ret" /tmp/pacman-log.txt
					ret="$(cat /tmp/pacman-ret)"
					if [ "$ret" != "0" ]; then
						head -n -1 /tmp/pacman-log.txt | tail -n +2 > ~/pacman-log.txt
						info "Error" "pacman exited with a non-zero status code ($ret)!\nAn error report has been saved to ~/pacman-log.txt.\nIf you need help, please contact support!" 9 60
						return "$ret"
					fi
					sleep 1
					rm -f /tmp/pacman-log.txt /tmp/pacman-ret
					return 0
				}

				#now we actually install the stuff, using latest known firmware
				b43_firmware_url="https://web.archive.org/web/20150117040036/http://www.lwfinger.com/b43-firmware/broadcom-wl-6.30.163.46.tar.bz2"
				b43_firmware_sha256="a07c3b6b277833c7dbe61daa511f908cd66c5e2763eb7a0859abc36cd9335c2d"
				b43_tmpdir=$(mktemp -d)

				if ! command -v b43-fwcutter >/dev/null 2>&1; then
					yesno "Confirmation" "b43-fwcutter is required but not installed. Install now?" 6 60
					case $? in
						0)
							pacmanWrapper b43-fwcutter|| {
							# failed...
							continue
						} ;;
						*) continue ;;
					esac
				fi

				info_autoclose "Please wait" "Downloading the Broadcom firmware." 15 40
				sleep 1

				if ! command -v wget >/dev/null 2>&1; then
					info "Error" "Wget is not installed. Cannot continue." 15 40
					continue
				fi

				wget -q --tries=3 --timeout=10 --dns-timeout=10 --read-timeout=300 -O "$b43_tmpdir/b43.tar.bz2" "$b43_firmware_url"
				b43_wget_error="$?"

				if [ "$b43_wget_error" -ne 0 ] || [ ! -f "$b43_tmpdir/b43.tar.bz2" ]; then
					info "Error" "Failed to download Broadcom firmware! (Wget exit $b43_wget_error)" 15 40
					continue
				fi

				if ! echo "$b43_firmware_sha256  $b43_tmpdir/b43.tar.bz2" | sha256sum -c --status -; then
					info "Error" "Failed to verify the downloaded Broadcom firmware!" 15 40
					continue
				fi

				info_autoclose "Please wait" "Downloaded successfully, now installing, please wait..." 15 40
				sleep 1

				tar -xjf "$b43_tmpdir/b43.tar.bz2" -C "$b43_tmpdir"


				#if you change the firmware version, you will also need to change this
				b43-fwcutter -w "$b43_tmpdir" "$b43_tmpdir/broadcom-wl-6.30.163.46.wl_apsta.o"

				if [ ! -f "$b43_tmpdir/b43/ucode5.fw" ]; then
					info "Error" "Failed to extract the downloaded Broadcom firmware!" 15 40
					continue
				fi

				mv "$b43_tmpdir"/b43/* /lib/firmware/b43/

				if [ ! -f /lib/firmware/b43/ucode5.fw ]; then
					info "Error" "Failed to install the extracted Broadcom firmware!" 15 40
					continue
				fi

				# disable QoS or else it's not at all stable
				echo "options b43 qos=0" > /etc/modprobe.d/b43.conf
				
				info_autoclose "Please wait" "Done!  Reloading Wi-Fi config, please wait..." 15 40
				sleep 1
				rmmod b43
				modprobe b43
			fi
			;;
		4)
			info "Help" "The Wii uses a Broadcom 4318 Wi-Fi Card and needs firmware to operate. For legal reasons, Wii-Linux cannot ship with the original proprietary Broadcom firmware.\n\nWii-Linux ships with the \"OpenFWWF\" open-source implementation of the firmware for this card, and the proprietary Broadcom firmware requires extraction from a proprietary driver blob.\n\nThe proprietary Broadcom firmware offers about double the Wi-Fi performance (9mbps download/2mbps upload) compared to OpenFWWF.\n\nConfigMii can download and install the proprietary Broadcom firmware for you (existing internet connection via OpenFWWF or USB Ethernet is required) if you are OK with using proprietary firmware and would like the improved performance." 20 70 ;;
		0|255)
			clear
			exit 0;;
	esac

done
