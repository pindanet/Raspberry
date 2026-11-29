#!/bin/bash
# For Raspberry Pi OS Trixie Lite
# wget https://github.com/pindanet/Raspberry/raw/master/dining/install.sh
# bash install.sh

# ToDo
# ====
# add video=HDMI-A-1:1920x1200M@60 at start of line in /boot/firmware/cmdline.txt + space, to force screen without active monitor

router="mymodem.home"

# DS18B20 Temperature Sensor
# GPIO4 (7) naar Data (Geel) naar 4k7 naar 3,3 V (Rood)(GPIO17)
# GND (9) naar GND (Zwart)
# GPIO17 (11) naar Vdd (Rood)
powergpio=17

# Test if executed with Bash
case "$BASH_VERSION" in
  "") echo "usage: bash install.sh"
      exit;;
esac

cat /sys/firmware/devicetree/base/model

echo -e "\nFull Upgrade"
echo "============"
sudo apt update && sudo apt -y full-upgrade

echo "Install micro (nano alternative)"
sudo apt install micro
mkdir .config/micro
tee .config/micro/settings.json > /dev/null <<EOF
{
  "tabstospaces": true,
  "tabsize": 2,
  "clipboard": "terminal",
  "savecursor": true
}
EOF
sudo mkdir -p /root/.config/micro
sudo cp .config/micro/settings.json /root/.config/micro/

echo "Install Wayland"
echo "==============="
sudo apt install labwc seatd xdg-user-dirs libgl1-mesa-dri wtype -y
mkdir -p .config/labwc
sudo raspi-config nonint do_boot_behaviour "B2"  # https://www.raspberrypi.com/documentation/computers/configuration.html
echo 'if [[ "$(who am i)" == *\(*\) ]]; then' >> .bashrc
echo '  tail /var/www/html/data/debug.txt' >> .bashrc
#echo '  echo "SSH"' >> .bashrc
echo 'else' >> .bashrc
echo '  # Disable Power led' >> .bashrc
echo '  echo 0 | sudo tee /sys/class/leds/PWR/brightness' >> .bashrc
echo '  # Disable Activity led' >> .bashrc
echo '  echo none | sudo tee /sys/class/leds/ACT/trigger' >> .bashrc
echo '  labwc' >> .bashrc
echo 'fi' >> .bashrc
# Auto-hide mouse cursor
cat > .config/labwc/rc.xml << 'EOF'
<?xml version="1.0"?>
<labwc_config>
  <keyboard>
    <keybind key="A-W-h">
      <action name="HideCursor"/>
    </keybind>
  </keyboard>
</labwc_config>
EOF

grep ^dtoverlay=w1-gpio /boot/firmware/config.txt
if [ $? == 1 ]; then
  echo "Activate 1-Wire and DS18B20 Temperature Sensor"
  # Activate 1-Wire
  echo 'dtoverlay=w1-gpio' | sudo tee -a /boot/firmware/config.txt
  # Activate DS18B20 Temperature Sensor
  echo 'w1-gpio' | sudo tee -a /etc/modules
  echo 'w1-therm' | sudo tee -a /etc/modules
fi

echo "Shutdown/Boot button"
echo "===================="
echo 'dtoverlay=gpio-shutdown' | sudo tee -a /boot/firmware/config.txt

echo "Install webserver"
echo "================="
sudo apt install apache2 libapache2-mod-fcgid php-bcmath php-bz2 php-common php-curl php-xml php-gd php-gmp php-ldap php-mbstring php-mysql php-odbc php-pgsql php-snmp php-soap php-sqlite3 php-tokenizer libapache2-mod-php -y
sudo apt install jq hdate fonts-noto-color-emoji -y

if test -f master.zip; then rm master.zip; fi
echo "Download and extract Github Repository"
echo "======================================"
wget https://github.com/pindanet/Raspberry/archive/refs/heads/master.zip
unzip -q master.zip
rm master.zip
sudo mkdir -p /var/www/html/data
sudo cp -r Raspberry-master/dining/var/www/html/* /var/www/html/
rm -r Raspberry-master/

sudo chown -R www-data:www-data /var/www/html/data

echo "Autostart fullscreen video"
echo "=========================="
# sudo apt install vlc -y
sudo apt install chromium -y
sudo chmod +x /var/www/html/background.sh
echo "/usr/bin/bash /var/www/html/autostart.sh &" >> .config/labwc/autostart

echo "Activate daily update"
echo "====================="
sudo chmod +x /var/www/html/PindaNetUpdate.sh
sudo mv /var/www/html/PindaNetUpdate.timer /etc/systemd/system/
sudo mv /var/www/html/PindaNetUpdate.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now PindaNetUpdate.timer

echo "Activate lights service"
echo "======================="
sudo chmod +x /var/www/html/lights.sh
sudo mv /var/www/html/PindaNetLights.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now PindaNetLights.service

# Disable Avahi, use router DNS
sudo systemctl disable --now avahi-daemon.service

# Check WiFi connection
#sudo apt install avahi-utils -y
sudo chmod +x /var/www/html/checkWiFi.sh
prompt="Enter your router name (ex: mymodem.home):"
while [ "$prompt" != "OK" ]; do
  read -p "$prompt " router;
  if ! ping -c 1 $router; then
    prompt="Network name does not exist or is unreachable. Try again:"
  else
    prompt="OK"
  fi
done
sudo sed -i "s/mymodem.home/$router/" /var/www/html/checkWiFi.sh
sudo mv /var/www/html/checkWiFi.timer /etc/systemd/system/
sudo mv /var/www/html/checkWiFi.service /etc/systemd/system/

sudo systemctl daemon-reload
sudo systemctl enable --now checkWiFi.timer

echo "Activate thermostat service"
echo "==========================="
sudo chmod +x /var/www/html/thermostat.sh
sudo mv /var/www/html/PindaNetThermostat.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now PindaNetThermostat.service

# sudo chmod +x /var/www/html/ds18b20.sh
# sudo mv /var/www/html/ds18b20.timer /etc/systemd/system/
# sudo mv /var/www/html/ds18b20.service /etc/systemd/system/
# sudo systemctl daemon-reload
# sudo systemctl enable --now ds18b20.timer

# systemctl list-timers
# journalctl -u ds18b20.service

sudo apt install wayout
#sudo apt install build-essential meson ninja-build scdoc git wayland-protocols libwayland-dev libcairo-dev libpango1.0-dev
#git clone https://git.sr.ht/~proycon/wayout
#cd wayout
#meson build
#ninja -C build
#sudo ninja -C build install
#cd

cat <<"EOF"
Update the following data files from a backup:
sudo mv temp.log /var/www/html/data/
EOF

echo "Ready, please restart"
echo "====================="
echo "sudo shutdown -r now"
