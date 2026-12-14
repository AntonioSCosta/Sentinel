#!/usr/bin/env bash
# Usage from the Godot directory: bash tools/film.sh /tmp/vau-review
# Requires Godot 4.7.2, a display, ffmpeg with libx264 and drawtext.
set -eu
dest="${1:?output directory}"
mkdir -p "$dest"/{mov,atm,caps}
dest=$(cd "$dest" && pwd)
if [ "${ENCODE_ONLY:-0}" != 1 ]; then
  for task in caps mov atm; do
    case "$task" in
      caps) mode="" ;;
      mov) mode=--motion ;;
      atm) mode=--skies ;;
    esac
    godot --audio-driver Dummy --resolution 960x540 --fixed-fps 24 -- "--capture=$dest/$task" $mode
  done
fi
cd "$dest"
codec=(-v error -y -threads 3 -c:v libx264 -preset fast -crf 15 -pix_fmt yuv420p -movflags +faststart)
font="font='DejaVu Sans':fontsize=27:fontcolor=0xf2da9b"
: > mov.txt
: > atm.txt
for n in 25 75 150; do
  ffmpeg -loglevel error -filter_complex_threads 2 \
    -framerate 24 -i "mov/$n-24-0-%03d.jpg" -framerate 24 -i "mov/$n-32-0-%03d.jpg" \
    -filter_complex "
    [0:v]split[l][l1];[1:v]split[r][r1];
    [l][r]hstack=inputs=2[top];
    [l1]crop=480:206:190:151,scale=960:412:flags=neighbor[cl];
    [r1]crop=480:206:190:151,scale=960:412:flags=neighbor[cr];
    [cl][cr]hstack=inputs=2[below];
    [top]pad=1920:668:0:72:color=0x141616,
    drawtext=$font:text='24 px':x=35:y=21,
    drawtext=$font:text='32 px':x=1810:y=21,
    drawtext=$font:text='SENTINEL    /    O VAU      ·      $n SOLDADOS':x=(w-tw)/2:y=21,
    drawtext=$font:text='Pormenor   ×2':x=(w-tw)/2:y=626[header];
    [header][below]vstack=inputs=2,drawbox=x=958:y=72:w=4:h=540:color=0x17181a:t=fill,drawbox=x=958:y=668:w=4:h=412:color=0x17181a:t=fill" \
    "${codec[@]}" "pair$n.mp4"
  echo "file 'pair$n.mp4'" >> mov.txt
done
labels=(Dia Chuva Noite)
for sky in 0 1 2; do
  ffmpeg -loglevel error -filter_threads 2 -framerate 24 -i "atm/75-32-$sky-%03d.jpg" \
    -vf "scale=1920:1080:flags=neighbor,drawtext=$font:text='${labels[$sky]}    /    75    ·    32 px':x=40:y=1010:box=1:boxborderw=14:boxcolor=0x161613@0.9" \
    "${codec[@]}" "sky$sky.mp4"
  echo "file 'sky$sky.mp4'" >> atm.txt
done
ffmpeg -v error -y -f concat -safe 0 -i mov.txt -c copy -movflags +faststart escala.mp4
ffmpeg -v error -y -f concat -safe 0 -i atm.txt -c copy -movflags +faststart atmosfera.mp4
