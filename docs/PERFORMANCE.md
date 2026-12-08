# Performance baseline

Measure the installed release build, never a debug build. Commands:
```bash
pid=$(pgrep -x Cubby)
top -l 7 -s 10 -pid $pid -stats pid,cpu,idlew,power,mem,threads   # 60 s
ps -o cputime= -p $pid                                             # before and after, for CPU ms
footprint -p $pid
log stream --style compact --predicate 'process == "Cubby"'        # what woke it
```

## 1.3 (2026-12-08), MacBook Air, macOS 27.2.1

| State | CPU | Idle wakeups | Memory |
| --- | --- | --- | --- |
| Idle, apps hidden, hover off, nothing watched | 80 ms a minute (0.13%) | 0 | 14 MB (19 MB in 1.0) |

- The 0.3–0.4% spikes every ~20 s come from macOS, not Cubby: the menu bar redrawing the copies of Cubby's status item, and AppKit indexing Cubby's menus for Spotlight. With apps hidden, Cubby runs no timers of its own.
- "Hide again after" is one `Task.sleep` for the whole delay, with a single busy check when it fires. It wakes Cubby once per period and doesn't poll.
- Not measured in 1.3: hover. In 1.0 it was 0.1% with 5 Hz sampling, independent of mouse movement (fix log, 2026-11-28). The sampler (`HoverWatcher.swift`) hasn't changed since then; 1.3 only moved what happens on hover into `Showing`.

## Earlier
- 1.0: Show When It Changes while watching one app: 0.1–0.2% (1.5 ms/s), reading every 3 s with 1 s slack, and stopped while apps are showing.
- 1.0: the Cubby bar refresh is 50–60 ms of AX scanning, off the main thread, after the bar is already on screen.
