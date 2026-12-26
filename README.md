# Dolmuşçuyuz

Android portrait driving-game prototype built with Godot 4.

## Project status

This repository was empty when development began. This commit establishes the first runnable prototype and Android build pipeline. It is **not yet a recreation of the reference game**: the reference gameplay video is not present in the current working session, and no original game assets were supplied.

## Current prototype scope

- Portrait Android project.
- Basic 3D minibus driving scene with touch controls.
- Local single-player play without internet.
- LAN room-code format for same-Wi-Fi sessions (implementation is an initial prototype and needs device testing).
- Three-player target; no vehicle damage.
- Low / medium / high graphics setting placeholder.

## Build

The GitHub Actions workflow builds a debug APK and uploads it as an artifact. The first workflow run must be checked before treating the APK as installable.

## Important

The project uses original placeholder geometry and sounds. Do not add copyrighted game assets, music, or recordings unless the project owner has permission or a suitable licence.


## Current implementation update

The current development branch now includes a larger procedural city block, sidewalks, apartment facades, trees, streetlights, bus stops, moving ambient traffic, an improved minibus body, a closer chase camera, and automatic day/night plus periodic rain effects. These are original placeholder assets, not a one-to-one recreation of the reference game. LAN multiplayer, traffic interactions, missions, phone apps, saving, and reference-map fidelity still require implementation and device testing.
