import 'dart:io';

import '../sensor/sensor_store.dart' show isBindkey, isMac, roomNames;
import '../smart_plug/smart_plug_store.dart' show configToJson, parsePlugConfigs;

/// Whitelisted keys -> validated secrets. Unknown keys and empty strings are ignored.
/// All-or-nothing: any error returns no secrets. `sensors` is merged with the stored rooms by the store.
({Map<String, Object?> secrets, String? speakerHost, List<String> errors}) validateConfig(Map<String, dynamic> f) {
  final secrets = <String, Object?>{}, errors = <String>[], sensors = <String, Object?>{};
  for (final (i, room) in roomNames.indexed) {
    final mac = '${f['mac$i'] ?? ''}'.trim().toUpperCase(), key = '${f['key$i'] ?? ''}'.trim();
    if (mac.isEmpty && key.isEmpty) continue;
    if (isMac(mac) && isBindkey(key)) {
      sensors[room] = {'mac': mac, 'key': key};
    } else {
      errors.add('$room: bad MAC or key');
    }
  }
  if (sensors.isNotEmpty) secrets['sensors'] = sensors;
  for (final k in const ['ics_url', 'ntfy_url']) {
    final v = '${f[k] ?? ''}'.trim();
    if (v.isEmpty) continue;
    final u = Uri.tryParse(v);
    if (u != null && (u.scheme == 'https' || u.scheme == 'webcal') && u.host.isNotEmpty) {
      secrets[k] = v;
    } else {
      errors.add('$k: must be https');
    }
  }
  final tp = '${f['tuya_plugs'] ?? ''}'.trim();
  if (tp.isNotEmpty) {
    try {
      secrets['tuya_plugs'] = [for (final c in parsePlugConfigs(tp)) configToJson(c)];
    } on FormatException catch (e) {
      errors.add('Smart plugs: ${e.message}');
    }
  }
  final tok = '${f['ntfy_token'] ?? ''}'.trim();
  if (tok.isNotEmpty) secrets['ntfy_token'] = tok;
  final host = '${f['speaker_host'] ?? ''}'.trim();
  final okHost = host.isEmpty || InternetAddress.tryParse(host)?.type == InternetAddressType.IPv4;
  if (!okHost) errors.add('speaker: IPv4 only');
  return (
    secrets: errors.isEmpty ? secrets : {},
    speakerHost: okHost && host.isNotEmpty ? host : null,
    errors: errors,
  );
}

/// One static form, no framework. `__STATUS__` becomes a JSON map of booleans ("set" badges); stored values are never sent.
const configFormHtml = r'''<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Smart Clock</title>
<style>body{font:16px sans-serif;max-width:480px;margin:auto;padding:12px}input{width:100%;padding:8px;margin:2px 0 10px;box-sizing:border-box}small{color:#666}</style>
</head><body><h3>Smart Clock setup</h3><form id="f"></form><p id="m"></p>
<script>
const st=__STATUS__,t=new URLSearchParams(location.search).get('t');
const F=[['mac0','Living Room MAC','sensors'],['key0','Living Room bindkey','sensors'],
['mac1','Bedroom MAC','sensors'],['key1','Bedroom bindkey','sensors'],
['mac2','Bathroom MAC','sensors'],['key2','Bathroom bindkey','sensors'],
['ics_url','Calendar iCal URL','ics_url'],['ntfy_url','ntfy topic URL','ntfy_url'],
['ntfy_token','ntfy token','ntfy_token'],['speaker_host','Speaker IPv4',''],
['tuya_plugs','Smart plugs (paste tinytuya devices.json)','tuya_plugs']];
const f=document.getElementById('f');
for(const [n,l,s] of F){const b=s?(st[s]?' <small>(set)</small>':' <small>(not set)</small>'):'';
f.insertAdjacentHTML('beforeend','<label>'+l+b+(n=='tuya_plugs'?'<textarea name="'+n+'" rows="6" autocomplete="off" style="width:100%;box-sizing:border-box"></textarea>':'<input name="'+n+'" autocomplete="off">')+'</label>');}
f.insertAdjacentHTML('beforeend','<button>Save</button>');
f.onsubmit=async e=>{e.preventDefault();const d={};new FormData(f).forEach((v,k)=>d[k]=v);
const r=await fetch('/?t='+encodeURIComponent(t),{method:'POST',body:JSON.stringify(d)});
const j=await r.json();document.getElementById('m').textContent=j.ok?'Saved. You can close this page.':j.errors.join('; ');};
</script></body></html>''';
