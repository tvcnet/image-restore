#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build
cp Tests/PreviewHarness.txt build/PreviewHarness.swift
swiftc -D SWIFT_PACKAGE -parse-as-library Sources/{PhotoModels,Imaging,Session,Viewer,RestoreTheme,Views}.swift build/PreviewHarness.swift -o build/Preview
build/Preview
