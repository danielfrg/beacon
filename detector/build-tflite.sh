#!/usr/bin/env bash
# Builds TensorFlow Lite, the library that runs the model, into lib/. Takes some minutes, once.
# Needs git, cmake and a C++ compiler.
set -euo pipefail

# The version the Coral's driver is made for. They have to match.
version=2.17.1
source=${TENSORFLOW_SOURCE:-https://github.com/tensorflow/tensorflow.git}
cache=${XDG_CACHE_HOME:-$HOME/.cache}/beacon
code=$cache/tensorflow-$version
build=$cache/tflite-$version-build
here=$(cd "$(dirname "$0")" && pwd)

if [ ! -d "$code" ]; then
    mkdir -p "$cache"
    rm -rf "$code.part"
    git clone --depth 1 --branch "v$version" "$source" "$code.part"
    mv "$code.part" "$code"
fi

# New versions of Clang don't accept how this names the function.
perl -pi -e 's/std::abs<(float|int32_t)>/static_cast<$1 (*)($1)>(std::abs)/g' \
    "$code/tensorflow/lite/kernels/elementwise.cc"

# For libraries it downloads that are too old for new versions of cmake.
export CMAKE_POLICY_VERSION_MINIMUM=3.5
cmake -S "$code/tensorflow/lite/c" -B "$build" \
    -DCMAKE_BUILD_TYPE=Release -DTFLITE_ENABLE_GPU=OFF -Wno-dev
cmake --build "$build" --parallel "${JOBS:-4}"

mkdir -p "$here/lib"
cp "$build"/libtensorflowlite_c.* "$here/lib/"
