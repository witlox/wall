# Getting started

**There is no finished tool yet.** The engine does not exist, and neither does a monitor that boots. Two things you can
try today:

| Try | Shows | Needs |
|---|---|---|
| [the monitor's decisions](#watch-the-monitor-decide) | what the monitor will accept and refuse, on a machine that exists only in memory | Rust |
| [`unbox`](#run-an-image-as-a-confined-process) | a container image that runs as a confined Linux process | Linux, root, Rust, Docker |

Do not use either to protect anything.

## Watch the monitor decide

    git clone https://github.com/witlox/wall.git
    cd wall
    cargo test -p acceptance --test scenarios

Each scenario gives a signed plan to the code that will run in the monitor, and prints what happens. For example:

```
Scenario Outline: A program that is not what the plan names does not start
 ✔  Given a signed plan that would be accepted
 ✔  And one byte of the first program of "control" is changed
 ✔  When the machine starts with that plan
 ✔  Then the plan is refused because the program of "control" is not what the plan names
```

The signatures, digests and page tables are real. The machine is not: it is a piece of memory in the test. All scenarios
are in [specs/features/](../specs/features/README.md), also those that wait for something.

## Run an image as a confined process

`unbox` is a prototype. It takes a container image and runs its program as a confined Linux process. The program gets
the files, ports and system calls you name, and nothing else. It shares your kernel, so it does not hold against a
program with a kernel exploit.

### What you need

- x86-64 Linux with kernel 6.7 or later and Landlock switched on
- root, because `unbox` starts as root and then gives it up
- Rust, to build it, and Docker, here only to fetch and unpack an image

### Run a web server

Build it:

    git clone https://github.com/witlox/wall.git
    cd wall/prototypes/unbox
    cargo build --release

Fetch an image and unpack it into a folder with its files in `root/` and its settings in `config.json`:

    IMAGE=joseluisq/static-web-server:2
    docker pull $IMAGE
    mkdir -p web/root
    docker image inspect $IMAGE --format '{"config":{{json .Config}}}' > web/config.json
    id=$(docker create $IMAGE) && docker export $id | tar -x -C web/root && docker rm $id

See what `unbox` makes of it. This starts nothing:

    target/release/unbox plan web

Run it. `web-stage` is a folder that must not exist yet:

    sudo target/release/unbox run web web-stage \
        --ro /public --bind 8080 --env SERVER_PORT=8080 --syscalls examples/sws.sys

Open <http://127.0.0.1:8080>. Stop it with Ctrl-C, and run `sudo rm -r web-stage` before the next run.

### See it refuse

| Change | What happens |
|---|---|
| `--env SERVER_PORT=8081`, still with `--bind 8080` | the server cannot open port 8081: *Permission denied* |
| remove the line `listen` from a copy of `sws.sys` and use that | the kernel ends the program: *Bad system call* |

### Your own image

| Option | Gives the program |
|---|---|
| `--ro PATH` | a file or folder from the image, to read |
| `--rw PATH` | an empty folder it may write to |
| `--bind PORT` | a TCP port to listen on |
| `--env NAME=VALUE` | an environment variable |
| `--snapshot PATH` | a frozen copy of a file of your machine, such as `/proc/meminfo` |
| `--binary PATH` | nothing, but names the program when the image starts with a shell script |
| `--syscalls FILE` | the system calls in the file. **Without this option there is no filter** |

To make the list of system calls, run the program without `--syscalls` under `strace -f` and use all of it. A call you
missed ends the program later. The [unbox page](../prototypes/unbox/README.md) has two more images that work, and the
known gaps.

## Where this is going

One signed configuration file will describe everything that runs on a machine. You change the file, and the machine
follows it or keeps what it had. A sketch is in [design.md](design.md#configuration), and what is promised so far in
[guarantees.md](guarantees.md).
