#!/bin/bash
# For Raspberry Pi OS Trixie Lite
# wget https://github.com/pindanet/Raspberry/raw/master/domoticaController/install.sh
# bash install.sh

# ToDo
# SSL communication LMI_261-22 p62
# Activate Serial Hardware
# Activate PiCamera

router="mymodem.home"

# Hardware
# Touch Display (https://www.raspberrypi.com/documentation/accessories/display.html)
# 5v (2) > Vcc
# GND (14) > Gnd

# DS18B20 Temperature Sensor
# GPIO4 (7) naar Data (Yellow) naar 4k7 naar 3,3 V (Red or Orange)(GPIO17)
# GND (9) naar GND (Black or White)
# GPIO17 (11) naar Vdd (Red or Orange)
powergpio=17

# Shutdown button
# Gnd (20) > Gnd (Black)
# GPIO10 (19) > Shutdown button (White)

# BH1750 Light Sensor (not used)
# 3.3 V (1) naar VIN (Rood)
# SDA (3) naar SDA   (Grijs)
# SCL (5) naar SCL   (Wit)
# GND (6) naar GND   (Bruin)

# Test if executed with Bash
case "$BASH_VERSION" in
  "") echo "usage: bash install.sh"
      exit;;
esac

cat /sys/firmware/devicetree/base/model

echo -e "\nFull Upgrade"
echo "============"
sudo apt update && sudo apt -y upgrade
sudo rpi-eeprom-update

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
sudo apt install labwc seatd xdg-user-dirs libgl1-mesa-dri wtype acl -y
mkdir -p .config/labwc
sudo raspi-config nonint do_boot_behaviour "B2"  # https://www.raspberrypi.com/documentation/computers/configuration.html
echo 'if [[ "$(who am i)" == *\(*\) ]]; then' >> .bashrc
echo '  tail /var/www/html/data/debug.txt' >> .bashrc
echo 'else' >> .bashrc
echo '  # Disable Power led' >> .bashrc
echo '  #echo 0 | sudo tee /sys/class/leds/PWR/brightness' >> .bashrc
echo '  # Disable Activity led' >> .bashrc
echo '  #echo none | sudo tee /sys/class/leds/ACT/trigger' >> .bashrc
echo '  while [ "$(hostname -I)" = "" ]; do' >> .bashrc
echo '    echo "Waiting for the network..."' >> .bashrc
echo '    sleep 1' >> .bashrc
echo '  done' >> .bashrc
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
  # Set IQaudIODAC DigiAMP+ default
  sudo sed -i 's/^dtparam=audio=on/#&/' /boot/firmware/config.txt
  sudo sed -i "/auto_initramfs=1/a \\\n# Some magic to prevent the normal HAT overlay from being loaded\ndtoverlay=\n# And then choose one of the following, according to the model:\ndtoverlay=rpi-digiampplus" /boot/firmware/config.txt
  echo "Activate I2C and BH1750 Light Sensor"
  # Activate I2C
#  sudo sed -i 's/^#dtparam=i2c_arm=on/dtparam=i2c_arm=on/' /boot/firmware/config.txt
#  echo 'i2c-dev' | sudo tee -a /etc/modules
  # Activate BH1750 Light Sensor
#  echo 'dtoverlay=i2c-sensor,bh1750' | sudo tee -a /boot/firmware/config.txt
fi

echo "Shutdown button"
echo "==============="
echo 'dtoverlay=gpio-shutdown,gpio_pin=10,active_low=1,gpio_pull=up' | sudo tee -a /boot/firmware/config.txt

echo "Install webserver"
echo "================="
sudo apt install apache2 libapache2-mod-fcgid php-bcmath php-bz2 php-common php-curl php-xml php-gd php-gmp php-ldap php-mbstring php-mysql php-odbc php-pgsql php-snmp php-soap php-sqlite3 php-tokenizer libapache2-mod-php -y
sudo apt install mpg123 imagemagick jq hdate -y

if test -f master.zip; then rm master.zip; fi
echo "Download and extract Github Repository"
echo "======================================"
wget https://github.com/pindanet/Raspberry/archive/refs/heads/master.zip
unzip -q master.zip
rm master.zip
sudo cp -r Raspberry-master/domoticaController/var/www/html/* /var/www/html/
rm -r Raspberry-master/

echo "Activate thermostat service"
echo "==========================="
sudo chmod +x /var/www/html/thermostat.sh
sudo mv /var/www/html/PindaNetThermostat.service /etc/systemd/system/
sudo systemctl daemon-reload
#sudo systemctl enable --now PindaNetThermostat.service

#sudo chmod +x /var/www/html/ds18b20.sh
sudo chown -R www-data:www-data /var/www/html/data
# Enable set touchscreen brightness
sudo usermod -a -G video www-data
sudo tee /etc/udev/rules.d/99-brightness.rules > /dev/null <<EOF
# allow brightness power control for everyone
ACTION=="add", SUBSYSTEM=="backlight", KERNEL=="10-0045", RUN+="/bin/chmod a+w /sys/class/backlight/10-0045/bl_power"
EOF
# Test with: udevadm test /sys/class/backlight/10-0045
# Activate without restart with: sudo udevadm trigger --verbose --action=add /sys/class/backlight/10-0045
# Enable set audio volume
sudo usermod -a -G audio www-data
# Enable GPIO use
sudo usermod -a -G gpio www-data

echo "Autostart fullscreen browser" # https://core-electronics.com.au/guides/raspberry-pi-kiosk-mode-setup/
echo "============================"
sudo apt install chromium -y

echo "/usr/bin/bash /var/www/html/PindaNetAutostart.sh &" >> .config/labwc/autostart

# echo "Configure SSH remote login"
# echo "=========================="
# ssh-keygen
# ssh-copy-id -i $HOME/.ssh/id_rsa.pub pindadomo
# sudo cp .ssh/id_rsa /var/www/html/data/
# sudo chown www-data:www-data /var/www/html/data/id_rsa

echo "Activate daily update"
echo "====================="
sudo chmod +x /var/www/html/PindaNetUpdate.sh
sudo mv /var/www/html/PindaNetUpdate.timer /etc/systemd/system/
sudo mv /var/www/html/PindaNetUpdate.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now PindaNetUpdate.timer

# Check Upgrade history
# tail -3 /var/log/apt/history.log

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
# systemctl list-timers

#sudo chmod +x /var/www/html/
#sudo tee /etc/systemd/system/ds18b20.timer > /dev/null <<EOF
#[Unit]
#Description=Read DS18B20 Temperature sensor
#[Timer]
#OnBootSec=1min
#OnUnitActiveSec=1min
#Unit=ds18b20.service
#[Install]
#WantedBy=multi-user.target
#EOF

#sudo tee /etc/systemd/system/ds18b20.service > /dev/null <<EOF
#[Unit]
#Description=Read DS18B20 Temperature sensor
#[Service]
#Type=simple
#ExecStart=/var/www/html/ds18b20.sh
#EOF

#sudo systemctl daemon-reload
#sudo systemctl enable ds18b20.timer
#sudo systemctl start ds18b20.timer

# systemctl list-timers

#sudo apt install -y mosquitto mosquitto-clients
#sudo tee /etc/mosquitto/conf.d/pindadomo.conf > /dev/null <<EOF
#listener 1883 0.0.0.0
#allow_anonymous true
#EOF
#sudo tee /etc/systemd/system/mqtt_log.service > /dev/null <<EOF
#[Unit]
#Description=Log MQTT Power
#[Service]
#Type=simple
#ExecStart=/var/www/html/mqtt_log.sh
#[Install]
#WantedBy=multi-user.target
#EOF
#sudo chmod +x /var/www/html/mqtt_log.sh

#sudo systemctl daemon-reload
#sudo systemctl restart mosquitto.service
#sudo systemctl enable mqtt_log.service
#sudo systemctl start mqtt_log.service

sudo apt install imagemagick -y
sudo tee /etc/systemd/system/luxmotion.service > /dev/null <<EOF
[Unit]
Description=Lux sensor and Motion detection
[Service]
Type=simple
ExecStart=/var/www/html/luxmotion.sh
[Install]
WantedBy=multi-user.target
EOF
sudo chmod +x /var/www/html/luxmotion.sh

sudo systemctl daemon-reload
sudo systemctl enable luxmotion.service
sudo systemctl start luxmotion.service

# Experimental PHP Lichtswitch
sudo tee /etc/systemd/system/PindaLights.service > /dev/null <<EOF
[Unit]
Description=My PHP Script Service
After=network.target

[Service]
Type=simple
ExecStart=/usr/bin/php /var/www/html/lights.php
Restart=always
RestartSec=5

User=www-data
Group=www-data

WorkingDirectory=/var/www/html/
Environment="ENV_VAR=production"
StandardOutput=journal
StandardError=journal
ExecStop=/bin/kill $MAINPID

[Install]
WantedBy=network-online.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable PindaLights.service
sudo systemctl start PindaLights.service

# Play Radio stream with ICY-META (stderr) output logging
#sudo tee /etc/systemd/system/PindaNetRadio.path > /dev/null <<EOF
#[Unit]
#Description=Monitor the /var/www/html/data/radio.cmd file for changes
#[Path]
#PathModified=/var/www/html/data/radio.cmd
#Unit=PindaNetRadio.service
#[Install]
#WantedBy=multi-user.target
#EOF

#sudo tee /etc/systemd/system/PindaNetRadio.service > /dev/null <<EOF
#[Unit]
#Description=Execute the script with Radio commands
#[Service]
#ExecStart=/bin/bash /var/www/html/PindaNetRadio.sh
#EOF

#sudo systemctl daemon-reload
#sudo systemctl enable PindaNetRadio.path
#sudo systemctl start PindaNetRadio.path

# PHP Websocket
#sudo tee /etc/systemd/system/PindaWebsocket.service > /dev/null <<EOF
#[Unit]
#Description=PHP Websocket Service
#After=network.target

#[Service]
#Type=simple
#ExecStart=/usr/bin/php /var/www/html/websocket.php
#Restart=always
#RestartSec=5

#User=$USER
#Group=$(id -gn)

#ExecStop=/bin/kill \$MAINPID

#[Install]
#WantedBy=network-online.target
#EOF

#sudo systemctl daemon-reload
# sudo systemctl enable PindaWebsocket.service
# sudo systemctl start PindaWebsocket.service

# Install Roc Network Audio
# https://gavv.net/articles/roc-0.4/#configure-pulseaudio-sink-input-roc-receiver
sudo apt install pipewire-audio pulseaudio-utils -y
mkdir -p ~/.config/pipewire/pipewire.conf.d
sudo mv /var/www/html/roc-source.conf ~/.config/pipewire/pipewire.conf.d/
sudo chown -R $(id -un):$(id -gn) .config/pipewire/pipewire.conf.d/roc-source.conf
systemctl restart --user pipewire.service

#sudo apt install g++ pkg-config scons ragel gengetopt libuv1-dev libunwind-dev libspeexdsp-dev libsox-dev libsndfile1-dev libssl-dev libpulse-dev git -y
#sudo apt install libtool intltool autoconf automake make cmake meson -y
#git clone https://github.com/roc-streaming/roc-toolkit.git
#cd roc-toolkit
#scons -Q --build-3rdparty=openfec
#sudo scons -Q --build-3rdparty=openfec install
#cd

cat <<"EOF"
Update the following data files from a backup:
sudo mv conf.json conf.php.json luxmax tasmota.log temp.log websocket.log /var/www/html/data/
Restore the data files owner and group
sudo chown -R www-data:www-data /var/www/html/data/*
EOF

# Restart Raspberry Pi
sudo systemctl reboot

#pactl info
#pactl list sink-inputs
#pactl list sinks short
#paplay /usr/share/sounds/alsa/Front_Center.wav
#curl -H "Icy-MetaData:1" --silent -L "http://icecast.vrtcdn.be/stubru-high.mp3" 2>&1 | mpg123 --icy-interval 8192 -f -12000 -
#pactl get-sink-volume alsa_output.platform-soc_sound.stereo-fallback
#pactl set-sink-volume alsa_output.platform-soc_sound.stereo-fallback 75%
