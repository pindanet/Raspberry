// ToDo
//
// Radio Metadata
//   streaming radio grabber metadata
//   https://github.com/cryptiksouls/icecast-shoutcast-metadata-grabber
//   <?php
//     passthru('curl -H "Icy-MetaData:1" --silent -L "http://icecast.vrtcdn.be/stubru-high.mp3" 2>&1',$err);
//   ?>
// lights, switches with icon-colors, background-color of tranparanty level
// See line starting with Test  initialize icons

const confName = "data/conf.php.json";
const memDir = "/dev/shm/";

var activePanel = "dashboard";

var dayNames = new Array("Zondag","Maandag","Dinsdag","Woensdag","Donderdag","Vrijdag","Zaterdag");
var monthNames = new Array("januari","februari","maart","april","mei","juni","juli","augustus","september","oktober","november","december");

function gotoSleep() {
  memVar("gotoSleep", function(e) {
    if (this.responseText != "exist") {
      // Set gotoSleep flag in all the rooms
      for (var room in conf.rooms) {
        touchFile(room, "gotoSleep");
      }
      setTimeout(radioPlay, 30000, "stop");
    }
  });
}
function wakeup() {
  memVar("gotoSleep", function(e) {
    if (this.responseText == "exist") {
      // Remove sleep flag in all the rooms
      for (var room in conf.rooms) {
        rmFile(room, "gotoSleep");
      }
      // Backlight inschakelen
      var xhr = new XMLHttpRequest();
      xhr.open('POST', "brightness.php", true);
      xhr.setRequestHeader("Content-type", "application/x-www-form-urlencoded");
      xhr.send("power=0");
    }
  });
}
function miniPanel(display) {
  document.getElementById("miniclock").style.display = display;
  document.getElementById("minitemp").style.display = display;
}
function checkStatus(el) {
  const idSplit = el.id.split("_");
  switch(idSplit[0]) {
    case "heater": // Update heater statussen
      memVar("pindatasmotastatus-" + idSplit[4], function(e) {
        if (this.responseText == "exist") {
          document.getElementById(el.id).src = "emoji/infrared-on.svg";
        } else {
          document.getElementById(el.id).src = "emoji/infrared-off.svg";
        }
      });
      break;
    case "light": // update light statusssen
      memVar("pindatasmotastatus-" + idSplit[5], function(e) {
        if (this.responseText == "exist") {
          document.getElementById(el.id).style.backgroundColor = idSplit[4];
        } else {
          document.getElementById(el.id).style.backgroundColor = "black";
        }
      });
      break;
  }
}
function updatePanel() {
  for (var room in conf.rooms) {
    if (conf.rooms[room].Name == activePanel) { // Update room panel
      var imgs = document.getElementById(conf.rooms[room].Name).getElementsByTagName("img");
      for (var i = 0; i < imgs.length; i++) {
        checkStatus(imgs[i]);
      }
      // Check tempWanted
      if (!!document.getElementById(room + "_AM")) {
        catTempWanted(room);
      }
    }
  }
}
function activatePanel(panel) {
  document.getElementById(activePanel).style.display = "none";
  activePanel = panel;
  document.getElementById(activePanel).style.display = "";
  if (panel != "dashboard") {
    miniPanel("");
    updatePanel();
  } else {
    miniPanel("none");
  }
}
function echoFile(room, file, text) {
  var xhr = new XMLHttpRequest();
  xhr.open('POST', "cli.php", true);
  xhr.setRequestHeader("Content-type", "application/x-www-form-urlencoded");
  subCmd = stringToHex("'" + text + "' > '" + memDir + file + "'");
  if (file == "tempWanted") {
    delete conf.rooms[room].thermostat.autoManual;
    xhr.xhrroom = room;
    xhr.onload = function(e) {
      if (this.status == 200 && this.readyState === 4) {
        catTempWanted(this.xhrroom);
      }
    };
  }
  xhr.send("cmd=wget&params="+stringToHex("-qO- http://" + conf.rooms[room].Hostname + "/cli.php --post-data 'cmd=echo&params=" + subCmd + "'"));
}
function rmFile(room, file) {
  var xhr = new XMLHttpRequest();
  xhr.open('POST', "cli.php", true);
  xhr.setRequestHeader("Content-type", "application/x-www-form-urlencoded");
  subCmd = stringToHex("'" + memDir + file + "'");
  xhr.send("cmd=wget&params="+stringToHex("-qO- http://" + conf.rooms[room].Hostname + "/cli.php --post-data 'cmd=rm&params=" + subCmd + "'"));
}
function touchFile(room, file) {
  var xhr = new XMLHttpRequest();
  xhr.open('POST', "cli.php", true);
  xhr.setRequestHeader("Content-type", "application/x-www-form-urlencoded");
  subCmd = stringToHex("'" + memDir + file + "'");
  xhr.send("cmd=wget&params="+stringToHex("-qO- http://" + conf.rooms[room].Hostname + "/cli.php --post-data 'cmd=touch&params=" + subCmd + "'"));
}
function memVar(varName, func) {
  var xhr = new XMLHttpRequest();
  xhr.open('POST', "var.php", true);
  xhr.setRequestHeader("Content-type", "application/x-www-form-urlencoded");
  xhr.func = func;
  xhr.onload = function(e) {
    if (this.status == 200 && this.readyState === 4) {
      this.func(e);
    }
  };
  xhr.send("var=" + varName);
}
function catTempWanted(room) {
console.log("catTempWanted(" + room + ")");
  if (!!document.getElementById(room + "_AM")) {
    if (typeof conf.rooms[room].thermostat.autoManual == 'undefined') { // Check tempWanted on device
      var xhr = new XMLHttpRequest();
      xhr.open('POST', "cli.php", true);
      xhr.setRequestHeader("Content-type", "application/x-www-form-urlencoded");
      subCmd = stringToHex("'" + memDir + "tempWanted'");
      xhr.xhrroom = room;
      xhr.onload = function(e) {
        if (this.status == 200 && this.readyState === 4) {
          conf.rooms[this.xhrroom].thermostat.autoManual = JSON.parse(JSON.parse(this.responseText))[0];
          if (typeof conf.rooms[this.xhrroom].thermostat.autoManual == 'undefined') {
            conf.rooms[this.xhrroom].thermostat.autoManual = "Auto";
          }
          catTempWanted(this.xhrroom);
        }
      };
      xhr.send("cmd=wget&params="+stringToHex("-qO- http://" + conf.rooms[room].Hostname + "/cli.php --post-data 'cmd=cat&params=" + subCmd + "'"));
    } else { // autoManual has device temlpWanted
      if (conf.rooms[room].thermostat.autoManual == "Auto") {
        document.getElementById(conf.rooms[room].thermostat.sensorStatus).style.fontWeight = "";
        document.getElementById(room + "_AM").style.color = "white";
      } else {
        document.getElementById(conf.rooms[room].thermostat.sensorStatus).style.fontWeight = "bold";
        document.getElementById(room + "_AM").style.color = "orange";
        if (!isNaN(Number(conf.rooms[room].thermostat.autoManual))) {
          document.getElementById(room + "_manual").innerHTML = (conf.rooms[room].thermostat.autoManual / 1000).toFixed(1);
        }
      }
    }
  }
}
function heaterManual(idSplit, status) {
  if (typeof conf.rooms[idSplit[1]].thermostat.heaterManual == 'undefined') {
    conf.rooms[idSplit[1]].thermostat.heaterManual = {};
    conf.rooms[idSplit[1]].thermostat.heaterManual[idSplit[4]] = status;
    echoFile(idSplit[1], "tempWanted", "Manual");
    // document.getElementById(idSplit[1] + '_AM').innerHTML = "M";
    document.getElementById(idSplit[1] + '_AM').style.color = "orange";
    document.getElementById(conf.rooms[idSplit[1]].thermostat.sensorStatus).style.fontWeight = "bold";
  } else {
    if (typeof conf.rooms[idSplit[1]].thermostat.heaterManual[idSplit[4]] == 'undefined') {
      conf.rooms[idSplit[1]].thermostat.heaterManual[idSplit[4]] = status;
    } else {
      delete conf.rooms[idSplit[1]].thermostat.heaterManual[idSplit[4]];
      if (Object.keys(conf.rooms[idSplit[1]].thermostat.heaterManual).length == 0) {
        delete conf.rooms[idSplit[1]].thermostat.heaterManual;
        echoFile(idSplit[1], "tempWanted", "Auto");
        document.getElementById(idSplit[1] + '_AM').style.color = "";
        document.getElementById(conf.rooms[idSplit[1]].thermostat.sensorStatus).style.fontWeight = "";
      }
    }
  }
}

function elclick(event) {
  var id = event.target.id;
  switch(id) {
    case "clock":
    case "clockhours":
    case "dots":
    case "clockminutes":
    case "clockdaytemp":
    case "clockdate":
      wakeup();
      activatePanel("menu");
      break;
    case "menuradio":
      activatePanel("radio");
      radioPlay("getvol");
      break;
    case "miniclock":
    case "minitemp":
      activatePanel("dashboard");
      break;
    case "menuweather":
      activatePanel("weather");
      // Set weather URL
      document.getElementById('weather').contentDocument.location.href = "meteogram/meteogram.html?lat=" + conf.location.Latitude + "&lon=" + conf.location.Longitude + "&alt=" + conf.location.Altitude;
//      document.getElementById('weather').contentDocument.location.reload(true);
      break;
    case "gotosleep":
      gotoSleep();
      break;
    case "clockyear":
      var today = new Date();      
      if (event.target.innerHTML == conf.l10n.absent.substring(0, 4)) {
        // Remove tempWanted var in all the rooms
        for (var room in conf.rooms) {
          echoFile(room, "tempWanted", "Auto");
          if (!!document.getElementById(conf.rooms[room].thermostat.sensorStatus)) {
            document.getElementById(conf.rooms[room].thermostat.sensorStatus).style.fontWeight = "";
          }
        }
        event.target.innerHTML = today.getFullYear();
      } else if (event.target.innerHTML == conf.l10n.sleep) {
        gotoSleep();
        event.target.innerHTML = today.getFullYear();
      } else {
        // Set tempWanted var in all the rooms
        for (var room in conf.rooms) {
          echoFile(room, "tempWanted", conf.thermostat[conf.rooms[room].thermostat.tempAbsent] * 1000);
          if (!!document.getElementById(conf.rooms[room].thermostat.sensorStatus)) {
            document.getElementById(conf.rooms[room].thermostat.sensorStatus).style.fontWeight = "bold";
          }
        }
        event.target.innerHTML = conf.l10n.absent.substring(0, 4);
      }
      break;
    default:
      if (id.startsWith("menu")) {
        activatePanel(id.slice(4));
      } else {
        const idSplit = id.split("_");
        switch (idSplit[0]) {
          case "light":
            var xhr = new XMLHttpRequest();
            xhr.open('POST', "cli.php", true);
            xhr.setRequestHeader("Content-type", "application/x-www-form-urlencoded");
            xhr.onload = function(e) {
              if (this.status == 200) {
                const output = JSON.parse(this.responseText);
                if (output[0].includes(':"OFF"}')) {
                  document.getElementById(id).style.backgroundColor = "black";
                } else if (output[0].includes(':"ON"}')) {
                  document.getElementById(id).style.backgroundColor = idSplit[4];
                }
              }
            };
            if (idSplit[3] !== 'undefined') {
              xhr.send("cmd=wget&params="+stringToHex("-qO- http://" + idSplit[2] + "/cm?cmnd=Power" + idSplit[3] + "%20Toggle"));
            } else {
              xhr.send("cmd=wget&params="+stringToHex("-qO- http://" + idSplit[2] + "/cm?cmnd=Power%20Toggle"));
            }
            break;
          case "heater":
            var xhr = new XMLHttpRequest();
            xhr.open('POST', "cli.php", true);
            xhr.setRequestHeader("Content-type", "application/x-www-form-urlencoded");
            xhr.onload = function(e) {
              if (this.status == 200) {
                const output = JSON.parse(this.responseText);
                if (output[0].includes(':"OFF"}')) {
                  document.getElementById(id).src = "emoji/infrared-off.svg";
                  heaterManual(idSplit, "OFF");
                } else if (output[0].includes(':"ON"}')) {
                  document.getElementById(id).src = "emoji/infrared-on.svg";
                  heaterManual(idSplit, "ON");
                }
              }
            };
            if (idSplit[3] !== 'undefined') {
              xhr.send("cmd=wget&params="+stringToHex("-qO- http://" + idSplit[2] + "/cm?cmnd=Power" + idSplit[3] + "%20Toggle"));
            } else {
              xhr.send("cmd=wget&params="+stringToHex("-qO- http://" + idSplit[2] + "/cm?cmnd=Power%20Toggle"));
            }
            break;
          default:
          switch (idSplit[idSplit.length - 1]) {
            case "Incr":
              var temp = parseFloat(document.getElementById(idSplit[0] + "_manual").innerHTML);
              temp += conf.thermostat.IncrDecr;
              temp = temp.toFixed(1);
              document.getElementById(idSplit[0] + "_manual").innerHTML = temp;
              break;
            case "Decr":
              var temp = parseFloat(document.getElementById(idSplit[0] + "_manual").innerHTML);
              temp -= conf.thermostat.IncrDecr;
              temp = temp.toFixed(1);
              document.getElementById(idSplit[0] + "_manual").innerHTML = temp;
              break;
            case "manual":
            case "AM":
              if (document.getElementById(idSplit[0] + "_AM").style.color == "orange") { // Deactivate Manual
                delete conf.rooms[idSplit[0]].thermostat.heaterManual;
                echoFile(idSplit[0], "tempWanted", "Auto");
                document.getElementById(idSplit[0] + "_AM").style.color = "";
                document.getElementById(conf.rooms[idSplit[0]].thermostat.sensorStatus).style.fontWeight = "";
              } else { // Activate Manual
                echoFile(idSplit[0], "tempWanted", document.getElementById(idSplit[0] + "_manual").innerHTML * 1000);
                document.getElementById(idSplit[0] + "_AM").style.color = "orange";
                document.getElementById(conf.rooms[idSplit[0]].thermostat.sensorStatus).style.fontWeight = "bold";
              }
              break;
          }
        }
      }
  }
  event.stopPropagation();
console.log(new Date().toLocaleString("nl-BE", { dateStyle: "short", timeStyle: "short" }), id, event);
}
function radioPlay(cmd, channel = "none") {
  radioElem = document.getElementById("radioPlayer");
  volumeElem = document.getElementById("volumeinfo");
  switch(cmd) {
    case "play":
      radioElem.src = conf.radio.channel[channel].URL;
      volumeElem.innerHTML = conf.radio.channel[channel].volume;
      radioElem.volume = conf.radio.channel[channel].volume / 100;
      radioElem.play();
      break;
    case "stop":
      radioElem.pause();
      activatePanel("dashboard");
      break;
    case "getvol":
      volumeElem.innerHTML = radioElem.volume * 100;
      break;
    case "volume":
      radioElem.volume = channel / 100;
      volumeElem.innerHTML = channel;
      break;
    case "voldown":
      volume = parseInt(volumeElem.innerHTML);
      if ( volume == 0 ) { // Minimum Volume
        return;
      }
      volume -= 5;
      radioElem.volume = volume / 100;
      volumeElem.innerHTML = volume;
      break;
    case "volup":
      volume = parseInt(volumeElem.innerHTML);
      if ( volume == 100 ) { // Maximum Volume
        return;
      }
      volume += 5;
      radioElem.volume = volume / 100;
      volumeElem.innerHTML = volume;
      break;
  }
}
// define a function that converts a string to hex
const stringToHex = (str) => {
  let hex = '';
  for (let i = 0; i < str.length; i++) {
    const charCode = str.charCodeAt(i);
    const hexValue = charCode.toString(16);

    // Pad with zeros to ensure two-digit representation
    hex += hexValue.padStart(2, '0');
  }
  return hex;
};
function getTemp(room) {
  var xhr = new XMLHttpRequest();
  xhr.open('POST', "cli.php", true);
  xhr.setRequestHeader("Content-type", "application/x-www-form-urlencoded");
  xhr.onload = function(e) {
    if (this.status == 200 && this.readyState === 4) {
      const output = JSON.parse(this.responseText);
      if (!isNaN(output[0])) {
        conf.rooms[room].thermostat.temp = (parseFloat(output[0]) / 1000 + conf.rooms[room].thermostat.tempCorrection).toFixed(1);
        if (typeof conf.rooms[room].thermostat.sensorStatus !== 'undefined') {
          document.getElementById(conf.rooms[room].thermostat.sensorStatus).style.opacity="";
        }
      } else { // Fetching temp error
        if (typeof conf.rooms[room].thermostat.sensorStatus !== 'undefined') {
          document.getElementById(conf.rooms[room].thermostat.sensorStatus).style.opacity=".5";
        }
      }
    }
  };
  xhr.send("cmd=wget&params="+stringToHex("-qO- --post-data 'message=temp' http://" + conf.rooms[room].Hostname + "/wread.php"));
// Uitschakelen, Remove, Mag weg, ToDo, Hier
  // if (!!document.getElementById(conf.rooms[room].thermostat.sensorStatus)) {  // Check tempWanted
  //   memVar("tempWanted", function(e) {
  //     var response = this.responseText.trim();
  //     document.getElementById(conf.rooms[room].thermostat.sensorStatus).style.fontWeight = "";
  //     if (response != "Auto" && response != "false") {
  //       document.getElementById(conf.rooms[room].thermostat.sensorStatus).style.fontWeight = "bold";
  //     }
  //   });
  // }
}
function checkTime(i) {
  if (i < 10) {i = "0" + i};  // add zero in front of numbers < 10
  return i;
}
async function startTime() {
// const start = performance.now();
// Check configuration
  let response = await fetch(confName);
  var disabled = false;
  if (typeof conf === 'undefined') { // Get configuration
    conf = await response.json();
    conf.lastModified = response.headers.get('Last-Modified');

    var HTMLCode = "";
    const weatherMenuEl = document.getElementById("menuweather");
    for (var room in conf.rooms) { // search Controller Room Name
      if (typeof conf.rooms[room].thermostat == 'undefined') { // Create dummy thermostat
        conf.rooms[room].thermostat = {};
      }
      if (conf.rooms[room].Hostname == conf.Controller) {
        conf.ControllerRoom = conf.rooms[room].Name;
      }
      HTMLCode += "<img id=\"menu" + conf.rooms[room].Name  + "\" class=\"menubutton\" onclick=\"elclick(event);\" src=\""+ conf.rooms[room].Icon + "\">";
    }
    weatherMenuEl.insertAdjacentHTML("afterend", HTMLCode);

    // Fill Radio panel with channels
    const radioPlayerEl = document.getElementById("radioPlayer");
    HTMLCode = "";
    for (var channel in conf.radio.channel) {
      HTMLCode += "<img class=\"menubutton\" onclick=\"radioPlay('play', '" + channel + "');\" src=\"" + conf.radio.channel[channel].logo  + "\">";
    }
    radioPlayerEl.insertAdjacentHTML("afterend", HTMLCode);

    const weatherPlayerEl = document.getElementById("weather");
    for (var room in conf.rooms) { // Fill Room panels
      HTMLCode = "<div id=\"" + conf.rooms[room].Name + "\" class=\"panel\" style=\"display:none;\">";
      HTMLCode += "  <h1><img class=\"menubutton\" src=\"" + conf.rooms[room].Icon + "\"> " + conf.rooms[room].Name + " <span id=\"temp_" + conf.rooms[room].Name + "\">--.- °C</span></h1>";
      HTMLCode += "<br>";
      if (typeof conf.rooms[room].thermostat.heater !== 'undefined') {
        for (var heater in conf.rooms[room].thermostat.heater) { // Fill Room Heater panel
          HTMLCode += "<img id=\"heater_" + room + "_" + conf.rooms[room].thermostat.heater[heater].Hostname + "_" + conf.rooms[room].thermostat.heater[heater].Channel + "_" + heater + "\" class=\"menubutton\" onclick=\"elclick(event);\" src=\"emoji/infrared-off.svg\">";
        }
        HTMLCode += "<div class=\"thermocontrolpanel\">";
        HTMLCode += "<button id=\"" + room + "_Incr\" onclick=\"elclick(event);\">+</button>";
        catTempWanted(room);
        HTMLCode += "<button id=\"" + room + "_AM\" onclick=\"elclick(event);\"><span id=\"" + room + "_manual\">20.0</span> °C</button>";
        HTMLCode += "<button id=\"" + room + "_Decr\" onclick=\"elclick(event);\">&ndash;</button>";
        // HTMLCode += "<button id=\"" + room + "_AM\" onclick=\"elclick(event);\">A</button>";
        HTMLCode += "</div>";
        HTMLCode += "<br>";
      }
      if (typeof conf.rooms[room].lights !== 'undefined') {
        for (var light in conf.rooms[room].lights) { // Fill Room Lights panel
          if (typeof conf.rooms[room].lights[light].disabled === 'undefined') {
            disabled = false;
          } else {
            disabled = conf.rooms[room].lights[light].disabled;
          }
          if (disabled == false) {
            HTMLCode += "<img id=\"light_" + room + "_" + conf.rooms[room].lights[light].Hostname + "_" + conf.rooms[room].lights[light].Channel + "_" + conf.rooms[room].lights[light].BackgroundColorOn + "_" + light;
            HTMLCode += "\" class=\"menubutton boxed\" onclick=\"elclick(event);\" src=\"" + conf.rooms[room].lights[light].Icon + "\">";
          }
        }
        HTMLCode += "<br>";
      }
      if (typeof conf.rooms[room].switches !== 'undefined') {
        for (var powerswitch in conf.rooms[room].switches) { // Fill Room switches panel
          if (typeof conf.rooms[room].switches[powerswitch].disabled === 'undefined') {
            disabled = false;
          } else {
            disabled = conf.rooms[room].switches[powerswitch].disabled;
          }
          if (disabled == false) {
            HTMLCode += "<img id=\"switch_" + conf.rooms[room].switches[powerswitch].Hostname;
            if (typeof conf.rooms[room].switches[powerswitch].Channel !== 'undefined') {
              HTMLCode += "_" + conf.rooms[room].switchew[powerswitch].Channel;
            }
            HTMLCode += "\" class=\"menubutton boxed\" onclick=\"elclick(event);\" src=\"" + conf.rooms[room].switches[powerswitch].Icon + "\">";
// Test  initialize icons
          }
        }
        HTMLCode += "<br>";
      }
      HTMLCode += "</div>";
      weatherPlayerEl.insertAdjacentHTML("afterend", HTMLCode);
    }
    // Activate sleep button on sleepTime
    // https://www.tutorialspoint.com/article/how-do-i-trigger-a-function-when-the-time-reaches-a-specific-time-in-javascript
    var now = new Date();
    var targetTime = new Date();
console.log("Activate sleep button");
    targetTime.setHours(conf.times.sleepTime.split(":")[0], conf.times.sleepTime.split(":")[1], 0, 0);
    // targetTime.setHours("17", "58", 0, 0);
    var delay = targetTime.getTime() - now.getTime();
    if (delay > 0) {
      setTimeout(function () {
        console.log(`Sleep button activated.`);
        document.getElementById('clockyear').innerHTML = conf.l10n.sleep;
        // for (var room in conf.rooms) {
        //   touchFile(room, "sleep");
        // }
      }, delay);
    } else {
      console.log("Time has already passed today");
    }
    for (let absentTime of conf.times.absent) {
      // absentTime = "15:34";
      targetTime.setHours(absentTime.split(":")[0], absentTime.split(":")[1], 0, 0);
      var delay = targetTime.getTime() - now.getTime() - 60000; // 1 minute before
      if (delay > 0) {
        console.log("Absent time " + absentTime  + " is set");
        setTimeout(function () {
          console.log(`Absent time " + absentTime  + " activated.`);
          // Set tempWanted var in all the rooms
          for (var room in conf.rooms) {
            echoFile(room, "tempWanted", conf.thermostat[conf.rooms[room].thermostat.tempAbsent] * 1000);
            if (!!document.getElementById(conf.rooms[room].thermostat.sensorStatus)) {
              document.getElementById(conf.rooms[room].thermostat.sensorStatus).style.fontWeight = "bold";
            }
          }
          document.getElementById('clockyear').innerHTML = conf.l10n.absent.substring(0, 4);
        }, delay);
      } else {
        console.log("Absent time " + absentTime  + " has already passed today");
      }
    }
  // End of configuration
  } else if (conf.lastModified !== response.headers.get('Last-Modified')) { // New configuration
    location.reload(true);
  }

  var today = new Date();
  var h = today.getHours();
  var m = today.getMinutes();
  m = checkTime(m);
  if ( m != document.getElementById('clockminutes').innerHTML) { // every minute
    document.getElementById("clockmonthday").innerHTML = today.getDate();
    document.getElementById("clockmonth").innerHTML = monthNames[today.getMonth()];
    if (!isNaN(document.getElementById("clockyear").innerHTML)) {
      document.getElementById("clockyear").innerHTML = today.getFullYear();
    }

    document.getElementById('clockday').innerHTML = dayNames[today.getDay()];
    document.getElementById('clockhours').innerHTML = h;
    document.getElementById('clockminutes').innerHTML = m;
    document.getElementById('miniclock').innerHTML = h + ":" + m;

    getTemp(conf.ControllerRoom);

    if (typeof conf.rooms[conf.ControllerRoom].thermostat.temp !== 'undefined') { // Temp received
      document.getElementById("clocktemp").innerHTML = conf.rooms[conf.ControllerRoom].thermostat.temp;
      document.getElementById("minitemp").innerHTML = conf.rooms[conf.ControllerRoom].thermostat.temp;
    }
    var tempColor = "lime";
    for (var room in conf.rooms) { // Update Room panels
      if (conf.rooms[room].Hostname != conf.Controller) {
        getTemp(room);
      }
      if (typeof conf.rooms[room].thermostat.temp !== 'undefined') { // Temp received
        document.getElementById("temp_"+conf.rooms[room].Name).innerHTML = conf.rooms[room].thermostat.temp + " °C";
      }
   	  if (typeof conf.rooms[room].thermostat.temp === 'undefined' || conf.rooms[room].thermostat.temp < 20) {
	      tempColor = "";
	    }
  //     if (!!document.getElementById(conf.rooms[room].thermostat.sensorStatus)) {  // Check tempWanted
  // console.log(room, document.getElementById(room + "_AM").style.color);
  //     }
// Bij getTemp Uitschakelen, Remove, Mag weg, ToDo, Hier
  // if (!!document.getElementById(conf.rooms[room].thermostat.sensorStatus)) {  // Check tempWanted
    // memVar("tempWanted", function(e) {
    //   var response = this.responseText.trim();
    //   document.getElementById(conf.rooms[room].thermostat.sensorStatus).style.fontWeight = "";
    //   if (response != "Auto" && response != "false") {
    //     document.getElementById(conf.rooms[room].thermostat.sensorStatus).style.fontWeight = "bold";
    //   }
    // });
  // }
    }
    document.getElementById("clockdaytemp").style.color = tempColor;
   // } else if (today.getSeconds() % 2 == 0) { // every 2 seconds
  }
  // every second
  memVar("event", function(e) {
    if (this.responseText == "exist") {
      // Blink the dots
      var dotsEl = document.getElementById("dots");
      if (dotsEl.style.visibility == "hidden") {
        dotsEl.style.visibility = "";
      } else {
        dotsEl.style.visibility = "hidden";
      }
    } else {
      document.getElementById("dots").style.visibility = "";
    }
  });
  for (var room in conf.rooms) { // Update Room panels
   if (conf.rooms[room].Name == activePanel) {
      updatePanel();
    }
    if (typeof conf.rooms[room].thermostat.heater !== 'undefined') {
      // Count active heaters
      var heaters = [];
      for (var i in conf.rooms[room].thermostat.heater) {
        heaters.push(i);
        // heaters[i] = conf.rooms[room].thermostat.heater[i].name;
      }
      var xhr = new XMLHttpRequest();
      xhr.open('POST', "countstatus.php", true);
      xhr.setRequestHeader("Content-type", "application/json;charset=UTF-8");
      xhr.xhrroom = room;
      xhr.xhrheaters = heaters;
      xhr.onload = function(e) {
        if (this.status == 200 && this.readyState === 4) {
          if (this.responseText > 0) {
            document.getElementById(conf.rooms[this.xhrroom].thermostat.sensorStatus).style.color = conf.rooms[this.xhrroom].thermostat.heater[this.xhrheaters[this.responseText - 1]].color;
          } else {
            document.getElementById(conf.rooms[this.xhrroom].thermostat.sensorStatus).style.color = "";
          }
        }
      };
      xhr.send(JSON.stringify(heaters));
    }
  }
// const ms = performance.now() - start;
// console.log('miliseconds elapsed: ' +  ms);
  startTimer = setTimeout(startTime, 1000); // every second
}
window.onload = startTime;
