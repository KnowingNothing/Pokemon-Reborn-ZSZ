#!/bin/zsh
cd "$(dirname "$0")" || exit 1
./dev run || { echo "请查看上方错误。按回车关闭。"; read -r; exit 1; }
