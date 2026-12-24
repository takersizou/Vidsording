#!/usr/bin/env bash
set -o pipefail
clear
printf '%s\n' 'dotREC | Twitch Live' '====================' 'Connected monitors:'
xrandr | grep ' connected' || true
printf 'DISPLAY: %s\n\n' "$DISPLAY"
sourcefile="$HOME/.sourcesdotrec.txt"
[[ -r "$sourcefile" ]] || { echo "Missing $sourcefile"; exit 1; }
get_source() { sed -n "s/^$1=//p" "$sourcefile" | head -n 1 | tr -d '"'; }
audiosistema=$(get_source audiosource)
audiomic=$(get_source micsource)
display=$(get_source display)
display=${display:-$DISPLAY}
[[ -n "$audiosistema" && -n "$display" ]] || { echo 'Missing system audio or display source.'; exit 1; }
display=${display%%+*}
[[ "$display" =~ ^:[0-9]+(\.[0-9]+)?$ ]] || { echo 'Invalid X11 display.'; exit 1; }
[[ "$display" == *.* ]] || display="$display.0"
ask_pattern() {
 local label="$1" regex="$2" variable="$3" value
 while :; do
  read -r -p "$label" value || exit 1
  if [[ "$value" =~ $regex ]]; then printf -v "$variable" '%s' "$value"; return; fi
  echo 'Invalid value. Please try again.'
 done
}
ask_choice() {
 local label="$1" variable="$2" value
 while :; do
  read -r -p "$label" value || exit 1
  case "$value" in y|Y|n|N) printf -v "$variable" '%s' "${value,,}"; return;; esac
  echo 'Enter y or n.'
 done
}
echo '--- SCREEN CAPTURE ---'
ask_pattern 'Capture resolution (WIDTHxHEIGHT, e.g. 1366x768): ' '^[0-9]+x[0-9]+$' videoSize
ask_pattern 'Capture FPS (1-60): ' '^[0-9]+$' fps
fps=$((10#$fps))
((fps>=1 && fps<=60)) || { echo 'FPS must be 1-60.'; exit 1; }
ask_pattern "Monitor coordinates (X,Y, e.g. 0,0) for ${display}+: " '^[0-9]+,[0-9]+$' coordenadas
echo; echo '--- AUDIO ---'
ask_pattern 'Microphone volume in dB (e.g. 5, -10, 0): ' '^-?[0-9]+([.][0-9]+)?$' volmic
ask_pattern 'System audio volume in dB (e.g. 5, -10, 0): ' '^-?[0-9]+([.][0-9]+)?$' volsystem
ask_pattern 'System audio delay in milliseconds (e.g. 150, 0): ' '^[0-9]+$' delayms
ask_choice 'Include microphone? (y/n): ' usemic
[[ "$usemic" != y || -n "$audiomic" ]] || { echo 'Missing microphone source.'; exit 1; }
echo; echo '--- VIDEO PROCESSING ---'
ask_choice 'Resize output video? (y/n): ' resize
filters=()
if [[ "$resize" == y ]]; then
 ask_pattern 'Output resolution (WIDTHxHEIGHT, e.g. 1280x720): ' '^[0-9]+x[0-9]+$' outputSize
 filters+=("scale=${outputSize/x/:}:flags=bicubic")
fi
filters+=(format=yuv420p)
video_filter=$(IFS=,; echo "${filters[*]}")
cat <<'PRESETS'

--- H.264 ENCODING PRESET ---
Faster presets use less CPU but compress less efficiently.
At the same bitrate, slower presets can improve image quality.
Twitch recommends STARTING with veryfast, not requiring it.
  ultrafast - Lowest CPU load; lower quality at the same bitrate.
  superfast - Very low CPU load; slightly better compression.
  veryfast  - Twitch's suggested starting point for x264.
  faster    - More CPU usage; improved compression.
  fast      - Higher CPU usage; better compression.
  medium    - Balanced compression; x264 standard preset.
  slow      - Heavy CPU usage; improved compression.
  slower    - Very heavy CPU usage; small additional gains.
  veryslow  - Extremely CPU-intensive; not ideal for live gaming.
  placebo   - Impractically slow; not recommended.
PRESETS
while :; do
 read -r -p 'Encoding preset: ' preset || exit 1
 case "$preset" in ultrafast|superfast|veryfast|faster|fast|medium|slow|slower|veryslow|placebo) break;; esac
 echo 'Choose a preset from the list.'
done
cat <<'BITRATE'

--- VIDEO BITRATE ---
Video bitrate controls how much upload bandwidth video uses.
Higher = more detail but requires a faster, more stable connection.
Lower = less bandwidth but more compression artifacts.
Illustrative starting points, NOT official Twitch minimums:
  400-800 kbps   - Very limited upload; try 360p / 24-30 FPS.
  800-1500 kbps  - Limited upload; try 480p / 30 FPS.
  1500-3000 kbps - Moderate upload; try 720p / 30 FPS.
  3000-6000 kbps - Better upload; try 720p / 30-60 FPS.
  6000+ kbps     - Faster upload; verify Twitch ingest limits.
Twitch recommends stable CBR and testing before going live.
BITRATE
ask_pattern 'Video bitrate (kbps, e.g. 2500): ' '^[0-9]+$' bitrate
bitrate=$((10#$bitrate))
((bitrate>=100 && bitrate<=50000)) || { echo 'Video bitrate out of range (100-50000).'; exit 1; }
cat <<'AUDIO'

--- AUDIO BITRATE (AAC) ---
Higher bitrate gives audio more detail but uses more upload bandwidth.
  64 kbps  - Low bandwidth; noticeable quality compromises.
  96 kbps  - Bandwidth-saving compromise for speech and games.
  128 kbps - Balanced stereo audio quality and bandwidth.
  160 kbps - More detail, slightly more upload usage.
  192 kbps - Higher quality; more upload bandwidth required.
These are selectable choices, not guaranteed Twitch recommendations.
AUDIO
while :; do
 read -r -p 'Audio bitrate (64/96/128/160/192 kbps): ' audiobitrate || exit 1
 case "$audiobitrate" in 64|96|128|160|192) break;; esac
 echo 'Choose one of the listed bitrates.'
done
total=$((bitrate+audiobitrate))
recommended=$(((total*125+99)/100))
printf '\nEstimated encoded bitrate: %s kbps (video + audio).\n' "$total"
printf 'Suggested minimum *stable* upload with 25%% headroom: ~%s kbps.\n' "$recommended"
echo 'Protocol overhead and fluctuations may increase actual bandwidth needs.'
echo 'Twitch recommends prioritizing a stable stream over maximum quality.'
echo; echo '--- TWITCH LIVE ---'
read -r -s -p 'Twitch stream key (hidden): ' streamkey || exit 1
echo
[[ -n "$streamkey" && "$streamkey" != *[[:space:]]* ]] || { echo 'Invalid stream key.'; exit 1; }
cat <<'TEST'

--- BANDWIDTH TEST ---
Bandwidth Test sends video to Twitch without showing it to viewers.
Use Twitch Inspector (https://inspector.twitch.tv/) to check health.
This tests your connection and encoder with the chosen settings.
Choose n for a REAL public live broadcast on your Twitch channel.
TEST
ask_choice 'Enable Bandwidth Test (no public live broadcast)? (y/n): ' bandwidthtest
streamurl="rtmp://ingest.global-contribute.live-video.net/app/$streamkey"
[[ "$bandwidthtest" == y ]] && streamurl+='?bandwidthtest=true'
echo; echo '--- REVIEW ---'
printf 'Capture: %s at %s FPS, offset %s\n' "$videoSize" "$fps" "$coordenadas"
printf 'Scaling: %s\nPreset: %s\nVideo bitrate: %s kbps\nAudio bitrate: %s kbps\n' "$resize" "$preset" "$bitrate" "$audiobitrate"
printf 'Microphone: %s\nBandwidth Test: %s\n' "$usemic" "$bandwidthtest"
ask_choice 'Start Twitch transmission now? (y/n): ' confirm
[[ "$confirm" == y ]] || { echo 'Canceled.'; exit 0; }
args=()
if [[ "$usemic" == y ]]; then
 args+=(-thread_queue_size 512 -f pulse -i "$audiomic")
 filter="[0:a]volume=${volmic}dB[mic];[1:a]adelay=${delayms}|${delayms},volume=${volsystem}dB[system];[mic][system]amix=inputs=2:duration=longest:normalize=0[audio_final]"
 video_index=2
else
 filter="[0:a]adelay=${delayms}|${delayms},volume=${volsystem}dB[audio_final]"
 video_index=1
fi
args+=(-thread_queue_size 512 -f pulse -i "$audiosistema")
args+=(-thread_queue_size 512 -f x11grab -video_size "$videoSize" -framerate "$fps" -i "${display}+${coordenadas}")
echo 'Streaming. Press q in FFmpeg to stop.'
ffmpeg "${args[@]}" \
 -filter_complex "$filter" -map "$video_index:v" -map '[audio_final]' \
 -vf "$video_filter" -c:v libx264 -preset "$preset" -pix_fmt yuv420p \
 -b:v "${bitrate}k" -minrate "${bitrate}k" -maxrate "${bitrate}k" \
 -bufsize "$((bitrate*2))k" -g "$((fps*2))" -keyint_min "$((fps*2))" -sc_threshold 0 \
 -c:a aac -b:a "${audiobitrate}k" -ar 44100 -ac 2 -f flv "$streamurl"
status=$?
unset streamkey streamurl
exit "$status"
