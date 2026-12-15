#!/bin/bash
# Assemble the 50-second gameplay trailer and copy raw game frames for the store.
# Argument is the temporary work folder from tools/record.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
stage=$(cd "$1" && pwd -P)
test -s "$stage/frames/take00003074.png"
test -s "$stage/frames/take.wav"
folder="$PWD/build/showcase"
mkdir -p "$folder/screens"
still() {
    local name
    printf -v name 'take%08d.png' "$((75+$2))"
    cp "$stage/frames/$name" "$folder/screens/$1.png"
    cmp -s "$stage/frames/$name" "$folder/screens/$1.png"
}
still 01-pilot 254
still 02-chart 404
still 03-crew 1562
still 04-logbook 1073
still 05-ice-wind 1239
still 06-gloss 709
still 07-test 1899
still 08-boat 2048
still 09-front 2454
# All 3,000 pictures are taken from the real game at native speed. Mix a clean
# pass of the score, so cutting between chapters never interrupts the melody.
ffmpeg -v error -y -ss 1.25 -i "$stage/frames/take.wav" -i game/audio/sailing_home.ogg \
    -filter_complex '[0:a]volume=1.62[sfx];[1:a]volume=1.14[music];[sfx][music]amix=inputs=2:normalize=0:duration=shortest,afade=t=in:d=0.16,afade=t=out:st=48.4:d=1.55,aresample=192000,alimiter=limit=0.78:level=false:latency=1,aresample=48000' \
    -ac 2 -ar 48000 -t 50 -c:a pcm_s24le "$stage/sea.wav"
input=(-v error -y -threads 4 -framerate 60 -start_number 75 -i "$stage/frames/take%08d.png")
video=(-frames:v 3000 -vf 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p' -colorspace bt709 -color_trc bt709 -color_primaries bt709
       -c:v libx264 -preset fast -threads 6 -profile:v high -level 4.2 -b:v 20M -maxrate 30M -bufsize 40M -g 120
       -force_key_frames 0,5,10,15,18.75,22.5,28.75,32.5,36.25,42.5,46.25 -passlogfile "$stage/encode")
echo 'Video pass 1'
ffmpeg "${input[@]}" "${video[@]}" -pass 1 -an -f null /dev/null
echo 'Video pass 2'
ffmpeg "${input[@]}" -i "$stage/sea.wav" "${video[@]}" -pass 2 -c:a aac -b:a 192k -ar 48000 -t 50 \
    -metadata title='Tidewatch Atoll | Gameplay' -movflags +faststart "$stage/Tidewatch-Atoll.mp4"
ffmpeg -v error -y -i "$stage/Tidewatch-Atoll.mp4" -vf 'fps=30,scale=1280:720:flags=lanczos' \
    -c:v libx264 -threads 5 -preset fast -crf 19 -g 60 -c:a copy -movflags +faststart "$stage/Tidewatch-preview.mp4"
for movie in Tidewatch-Atoll Tidewatch-preview; do
    ffprobe -v error -show_entries stream=codec_name,sample_rate,channels,r_frame_rate,nb_frames,width,height,bit_rate,duration -of compact "$stage/$movie.mp4"
    ffmpeg -xerror -v error -i "$stage/$movie.mp4" -f null -
    cp "$stage/$movie.mp4" "$folder/"
done
ffmpeg -hide_banner -i "$folder/Tidewatch-Atoll.mp4" -af ebur128=peak=true -vn -f null - 2>&1 | tail -15
