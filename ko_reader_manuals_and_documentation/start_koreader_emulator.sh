git clone https://github.com/koreader/koreader.git
sudo apt update
sudo apt install build-essential cmake ninja-build git pkg-config      liblua5.1-0-dev libfreetype6-dev libjpeg-dev libpng-dev      libgl1-mesa-dev libx11-dev libudev-dev libgdk-pixbuf2.0-dev      libsdl2-dev libsdl2-image-dev libharfbuzz-dev
cd koreader
./kodev build linux
cd koreader-linux-x86_64-linux-gnu/koreader && ./reader.lua