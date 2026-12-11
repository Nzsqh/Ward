# Contributing

Thanks for taking the time to help.

## Reporting a false positive

False positives are the most useful reports. Please include:

- what the player was doing (walking, a launch pad, a vehicle, a moving platform...)
- the `[Ward]` lines from the server output
- your Ward config, if you changed anything
- a small place file or steps to reproduce, if you can

## Reporting a bypass

If you found a way around a check, open an issue with the steps. Keep in mind that Ward only checks what the server can see; things like ESP or aimbots are out of scope.

## Pull requests

- Keep changes small and focused. One fix or feature per PR.
- Run the tests and the linters before opening it:

```
luau tests/run.luau
stylua src tests example
selene src example
```

- New detection logic should go in a module with no Roblox dependencies (like `Movement.luau`) so it can be covered by tests in `tests/`.
- Prefer fewer, reliable checks over many that are easy to bypass or that flag normal players.
