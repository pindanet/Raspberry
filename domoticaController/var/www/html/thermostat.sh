#!/bin/bash
# Thermostat 

# ToDo

source /var/www/html/functions.sh

function removeTempWanted {
  if [ -f ${memDir}tempWanted ]; then
    tempWanted=$(cat ${memDir}tempWanted)
    if [ "$tempWanted" == "Auto" ]; then # Switch back to thermostat
      for (( i=0; i<${#switchesStatus[@]}; i++ )); do # Get heater status
        tasmotaChannelSwitch $i
      done
      rm ${memDir}tempWanted
    fi
  fi
}

thermostat=$(echo $room | jq -r '.thermostat')
heaters=$(echo $thermostat | jq -r '.heater')
read -r tempCorrection powerGPIO < <(echo $thermostat | jq -r '[ .tempCorrection * 1000, .ds18b20.powerGPIO] | join(" ")')

while read -r json_record; do # save the order of the heaters
  switchesHostname+=("$json_record")
done < <(echo $heaters | jq -r '.[].Hostname')
while read -r json_record; do
  switchesChannel+=("$json_record")
done < <(echo $heaters | jq -r '.[].Channel')

timeVariables

read -r hysteresis < <(echo $jsonConf | jq -r '.thermostat.hysteresis * 1000')

declare -A tempVar
while IFS=' ' read var val; do
  if [[ ${var} == temp* ]]; then
    tempVar[${var}]=$val
  fi
done < <(echo $jsonConf | jq -r '.thermostat | keys[] as $k | "\($k) \(.[$k] * 1000)"')

# Get thermostat schedule
# Substitute time variables
for key in "${!timeVar[@]}"; do
  thermostat=${thermostat//$key/${timeVar[$key]}}
done

declare -A timeTemp
while IFS=' ' read timeVal tempVal; do
  tempCalc=$(echo ${tempVal} 1000 | awk '{printf "%d",$1*$2}')
  if (( $tempCalc == 0 )); then
    tempVal=${tempVar[${tempVal}]}
  else
    tempVal=${tempCalc}
  fi
  timeTemp["${timeVal}"]="${tempVal}"
done < <(echo $thermostat | jq -r '.schedule | keys[] as $k | "\($k) \(.[$k])"')

# Test environment
# testEnv="true"
# if [ -v testEnv ]; then
#   echo "Test Environment is active."
# 
# jsonConf=$(cat <<EOT
# {
#   "events": {
#     "Luc": {
#       "date": "2026-12-02",
#       "repeat": 0,
#       "begin": "11:00",
#       "end": "13:30",
#       "tempLiving": "tempAux",
#       "tempDining": "tempAux",
#       "tempKitchen": "tempOff"
#     },
#     "Peter": {
#       "date": "2026-11-03",
#       "repeat": 7,
#       "begin": "18:50",
#       "end": "18:51",
#       "tempLiving": "tempBureau",
#       "tempDining": "tempAux",
#       "tempKitchen": "tempOff"
#     }
#   },
# EOT
# )${jsonConf:1}

events=$(echo $jsonConf | jq -r '.events')
roomKey=$(echo $jsonConf | jq --arg jq_hostname_var $HOSTNAME -r '.rooms | to_entries[] | select(.value.Hostname==$jq_hostname_var) | .key')

# Substitute time variables
for key in "${!timeVar[@]}"; do
  events=${events//$key/${timeVar[$key]}}
done

while read -r event; do
  eventDate=$(echo $event | jq -r '.date')
  repeat=$(echo $event | jq -r '.repeat')
  if (( $repeat > 0 )); then
    while [[ "$eventDate" < "$dateToday" ]]; do
      eventDate=$(date -d "$eventDate $repeat day"  +'%F')
    done
  fi
  if [[ "$eventDate" == "$dateToday" ]]; then
    echo "${LINENO}: $eventDate $dateToday Event datum gevonden"
    eventTemp=${tempVar[$(echo $event | jq -r ".temp${roomKey}")]}
    if [[ "$eventTemp" != "null" ]]; then
      eventBegin=$(echo $event | jq -r ".begin")
      eventEnd=$(echo $event | jq -r ".end")
      echo "Event temp for $roomKey from $eventBegin to $eventEnd: $eventTemp"

      systemd-run --on-calendar=${eventBegin} sh -c "echo ${eventTemp} > ${memDir}tempWanted && chown www-data:www-data ${memDir}tempWanted && touch ${memDir}event"
      systemd-run --on-calendar=${eventEnd} sh -c "echo Auto > ${memDir}tempWanted && chown www-data:www-data ${memDir}tempWanted && touch ${memDir}event"
    fi
  fi
done < <(echo $events | jq -c '.[]')

# exit
# 
# fi
# End Test environment


# Initialise
echo "${LINENO}: Debug"
# if [ -f ${memDir}temp.count ]; then
#   rm ${memDir}temp.count
# fi
if [ -f ${memDir}heaterManual ]; then
  rm ${memDir}heaterManual
fi

dayOffTheMonth=$(date +%d)

while :; do
  # DS18B20
  # GPIO 17 (11) (switchable 3,3 V) naar Vdd (Rood)
  # GPIO4 (7) naar Data (Geel) naar 4k7 naar 3,3 V (Rood)
  # GND (9) naar GND (Zwart)
  output=$(cat /sys/bus/w1/devices/28-*/w1_slave)

  if [ $? -ne 0 ]; then # error
    # Reset DS18B20
    # Power off
    pinctrl set $powerGPIO op dl # DS18B20 temperature sensor power off
    # pinctrl set $pullupGPIO op dh # PullUp 1-wire Data
    sleep 3
    # Power on
    pinctrl set $powerGPIO op dh # DS18B20 temperature sensor power on
    sleep 5
    writeLog "Reset Ds18b20"
  else
    if [[ $output != *"YES"* ]]; then
      writeLog "Ds18b20 CRC error"
    else
      temp="${output#*t=}"
      if [ ! -f ${memDir}temp.count ]; then
        if [[ $temp == 0 ]]; then
          writeLog "Ds18b20 rejected first 0"
        else
          writeLog "Ds18b20 rejected first measurement"
          touch ${memDir}temp.count
        fi
      else
        echo $temp > ${memDir}temp
        # minimum maximum temp
        logfile="${dataDir}temp.log"
        timestamp=$(date +"%m/%d")
        if [ -f "${logfile}" ]; then
          dateminmax=$(grep "^${timestamp}," ${logfile})
          if [ -z "${dateminmax}" ]; then # first entry for date
            echo "${timestamp},${temp},${temp}" >> ${logfile}
          else # adjust min and max temp
            IFS="," read -r -a CSVarray <<< "$dateminmax"
            tempmin=${CSVarray[1]}
            tempmax=${CSVarray[2]}
            if [ ${temp%.*} -eq ${tempmax%.*} ] && [ ${temp#*.} \> ${tempmax#*.} ] || [ ${temp%.*} -gt ${tempmax%.*} ]; then
              tempmax=$temp
            fi
            if [ ${temp%.*} -eq ${tempmin%.*} ] && [ ${temp#*.} \< ${tempmin#*.} ] || [ ${temp%.*} -lt ${tempmin%.*} ]; then
              tempmin=$temp
            fi
            if [ ${tempmin} -lt ${CSVarray[1]} ] || [ ${tempmax} -gt ${CSVarray[2]} ]; then
              IFS="/" read -r month day <<< "${CSVarray[0]}"
              sed -i "/${month}\/${day}/c${month}\/${day},${tempmin},${tempmax}" ${logfile}
            fi
          fi
        else # Initialise log file
          echo "${timestamp},${temp},${temp}" >> $logfile
        fi

        now=$(date +"%H:%M")
        if [ -f ${memDir}gotoSleep ]; then # Goto bed
          echo Auto > ${memDir}tempWanted
          # Poweroff screen
          echo 1 > /sys/class/backlight/10-0045/bl_power
        fi

        removeTempWanted

        temp=$(($temp + $tempCorrection))
        if [ -f ${memDir}tempWanted ]; then # Manual temp
          wantedTemp=$(cat ${memDir}tempWanted)
        else # Get Scheduled temp
          for key in $(printf '%s\n' "${!timeTemp[@]}" | sort); do
            schedTime=$key
            if [[ ${key} == "24:00" ]]; then # bedtime
              if [ -f ${memDir}gotoSleep ]; then
                schedTime=$(date +"%H:%M")
              fi
            fi
            if [[ ! $now < ${schedTime} ]]; then # >=
              wantedTemp=${timeTemp[$key]}
            else
              break
            fi
          done
        fi
        if [ "$wantedTemp" != "Manual" ]; then # Switch the heaters manualy
          for (( i=0; i<${#switchesHostname[@]}; i++ )); do
            if (( $temp < $(($wantedTemp - $hysteresis * $i)) )); then # To cold, heater on
              tasmotaSwitch $i "ON"
            else
              tasmotaSwitch $i "OFF"
            fi
          done
        fi
        
      fi
    fi
  fi
    
  if [[ "$(stat $confFile | grep Modify)" != "$confDate" ]]; then # New configuration
    exit
  fi
  if [ "$dayOffTheMonth" != "$(date +%d)" ]; then # Reload configuration on day change
   exit
  fi

  sleep 60 # every minute
done
