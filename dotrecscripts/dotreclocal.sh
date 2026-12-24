#!/usr/bin/env bash
set -o pipefail
clear
printf '%s\n' 'dotREC | Local Recording' '========================' 'Connected monitors:'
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
if [[ "$usemic" == y ]]; then
 [[ -n "$audiomic" ]] || { echo 'Missing microphone source.'; exit 1; }
 ask_choice 'Save microphone separately as uncompressed WAV? (y/n): ' separate
else
 separate=n
fi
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
A faster preset uses less CPU but compresses less efficiently.
At the same bitrate, a slower preset can improve image quality.
  ultrafast - Lowest CPU load; lower quality at the same bitrate.
  superfast - Very low CPU load; slightly better compression.
  veryfast  - Good starting point for modest computers.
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
For LOCAL recording, bitrate controls file size and video quality.
Higher = more detail and larger files; lower = smaller files.
Unlike streaming, your internet upload speed does NOT matter.
Approximate examples (not fixed quality guarantees):
  1000-2500 kbps - Smaller files, reduced detail.
  2500-5000 kbps - Moderate file size and quality.
  5000-10000 kbps - More detail, larger files.
  10000+ kbps    - Higher detail and storage usage.
You may choose constant-quality CRF instead of a bitrate below.
BITRATE
while :; do
 echo '1) Target video bitrate (kbps)'
 echo '2) Constant quality (CRF, recommended for local recording)'
 read -r -p 'Video quality mode (1/2): ' qualitymode || exit 1
 case "$qualitymode" in 1|2) break;; esac
done
if [[ "$qualitymode" == 1 ]]; then
 ask_pattern 'Video bitrate (kbps, e.g. 5000): ' '^[0-9]+$' bitrate
 bitrate=$((10#$bitrate))
 ((bitrate>=100 && bitrate<=100000)) || { echo 'Bitrate must be 100-100000.'; exit 1; }
 video_args=(-b:v "${bitrate}k")
 quality_description="${bitrate} kbps"
else
 cat <<'CRF'
CRF: lower number = higher quality and larger files.
  18 - High quality, large files (your previous script setting).
  23 - Balanced starting point.
  28 - Smaller files, visibly more compression.
CRF
 ask_pattern 'CRF (0-51): ' '^[0-9]+$' crf
 crf=$((10#$crf))
 ((crf<=51)) || { echo 'CRF must be 0-51.'; exit 1; }
 video_args=(-crf "$crf")
 quality_description="CRF $crf"
fi
cat <<'AUDIO'

--- AUDIO BITRATE (AAC) ---
Higher bitrate gives audio more detail but creates larger files.
  64 kbps  - Low quality, small files.
  96 kbps  - Speech-focused, smaller files.
  128 kbps - Balanced quality and size.
  160 kbps - Better detail, slightly larger files.
  192 kbps - Higher quality (your previous script setting).
A separate WAV microphone track is uncompressed and does not use
this AAC bitrate setting.
AUDIO
while :; do
 read -r -p 'Audio bitrate (64/96/128/160/192 kbps): ' audiobitrate || exit 1
 case "$audiobitrate" in 64|96|128|160|192) break;; esac
 echo 'Choose one of the listed bitrates.'
done
echo; echo '--- LOCAL RECORDING ---'
read -r -p 'Recording filename (blank = timestamped output): ' nombregrabacion || exit 1
nombregrabacion=${nombregrabacion:-output-$(date +%Y%m%d_%H%M%S)}
[[ "$nombregrabacion" != '.' && "$nombregrabacion" != '..' && "$nombregrabacion" != *'/'* && "$nombregrabacion" != *$'\n'* && "$nombregrabacion" != *$'\r'* ]] || { echo 'Invalid filename.'; exit 1; }
carpetagrabacion="$nombregrabacion"
output="$carpetagrabacion/$nombregrabacion.mkv"
micoutput="$carpetagrabacion/${nombregrabacion}_mic.wav"
[[ ! -e "$output" && ( "$separate" != y || ! -e "$micoutput" ) ]] || { echo 'Output already exists; choose another name.'; exit 1; }
echo; echo '--- REVIEW ---'
printf 'Capture: %s at %s FPS, offset %s\n' "$videoSize" "$fps" "$coordenadas"
printf 'Scaling: %s\nPreset: %s\nVideo quality: %s\nAudio bitrate: %s kbps\n' "$resize" "$preset" "$quality_description" "$audiobitrate"
printf 'Microphone: %s\nSeparate microphone WAV: %s\nOutput: %s\n' "$usemic" "$separate" "$output"
ask_choice 'Start local recording now? (y/n): ' confirm
[[ "$confirm" == y ]] || { echo 'Canceled.'; exit 0; }
mkdir -p -- "$carpetagrabacion" || exit 1
args=()
if [[ "$usemic" == y ]]; then
 args+=(-thread_queue_size 512 -f pulse -i "$audiomic")
fi
args+=(-thread_queue_size 512 -f pulse -i "$audiosistema")
video_index=1
[[ "$usemic" == y ]] && video_index=2
args+=(-thread_queue_size 512 -f x11grab -video_size "$videoSize" -framerate "$fps" -i "${display}+${coordenadas}")
if [[ "$usemic" == y ]]; then
 if [[ "$separate" == y ]]; then
  # Like old option 7: the MKV contains only system audio; mic goes to WAV.
  filter="[0:a]volume=${volmic}dB[mic];[1:a]adelay=${delayms}|${delayms},volume=${volsystem}dB[audio_final]"
 else
  filter="[0:a]volume=${volmic}dB[mic];[1:a]adelay=${delayms}|${delayms},volume=${volsystem}dB[system];[mic][system]amix=inputs=2:duration=longest:normalize=0[audio_final]"
 fi
else
 filter="[0:a]adelay=${delayms}|${delayms},volume=${volsystem}dB[audio_final]"
fi
command=(ffmpeg "${args[@]}" -filter_complex "$filter" -map "$video_index:v" -map '[audio_final]' -vf "$video_filter" -c:v libx264 -preset "$preset" "${video_args[@]}" -pix_fmt yuv420p -c:a aac -b:a "${audiobitrate}k" "$output")
if [[ "$separate" == y ]]; then
 command+=(-map '[mic]' -c:a pcm_s16le "$micoutput")
fi
echo 'Recording. Press q in FFmpeg to stop.'
"${command[@]}"
