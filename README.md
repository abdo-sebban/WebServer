<h1 align="center">webserv</h1>
<p align="center"><b>A tiny HTTP server in x86-64 Assembly (Linux)</b></p>

<p align="center">
  <img src="img/image.png" alt="webserv browser screenshot" width="85%" />
</p>

## Overview

`webserv` is a minimal HTTP server built with raw Linux syscalls.
It handles:

- `GET /path` -> returns file content (`200 OK`)
- `POST /path` -> creates or overwrites file (`201 Created`)
- Missing file -> `404 Not Found`

This project focuses on low-level systems and networking fundamentals.

## Features

- Pure x86-64 assembly server
- Socket lifecycle: `socket -> bind -> listen -> accept`
- Concurrent clients with `fork`
- Manual HTTP parsing
- Local file serving and file writing
- Clean build with `make` or `build.sh`

## Architecture

```text
Client
  |
  v
socket(8080)
  -> bind
  -> listen
  -> accept loop
       -> fork
          -> child reads request
             -> parse method/path
             -> GET  -> open/read/send file
             -> POST -> find body/write file
             -> send status response
          -> close client and exit child
```

## Project Structure

```text
webserv/
|- src/
|  |- main.s
|- obj/
|  |- main.o
|- bin/
|  |- main
|- Makefile
|- build.sh
|- README.md
```

## Build and Run

```bash
# Build (default target is build)
make

# Run
make run
```

Or with script:

```bash
./build.sh
./bin/main
```

Server address:

```text
http://127.0.0.1:8080
```


<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://readme-typing-svg.herokuapp.com?center=true&vCenter=true&width=600&color=FFFFFF&weight=700&font=Fira+Code&lines=Knowledge+is+power.">
  <img src="https://readme-typing-svg.herokuapp.com?center=true&vCenter=true&width=600&color=000000&weight=700&font=Fira+Code&lines=Knowledge+is+power." />
</picture>
</p>

