# ErlSpy

ErlSpy is a chat-based multiplayer version of _The Resistance_, built in Erlang for the **UZH “Programming Languages and Paradigms” seminar**.  
Players join rooms, chat, and play the full game via simple text commands in the browser.

Live version: https://erlspy.fun  
Game rules: https://en.wikipedia.org/wiki/The_Resistance_(game)

## Features

- Browser-based chat UI (WebSockets)
- Multiple rooms and concurrent games
- Full game flow: roles, voting, missions, success/fail cards
- Erlang processes for chat, game logic, and supervision

## Requirements

Install:

- [**Erlang/OTP**](https://www.erlang.org/downloads)

- [**rebar3**](https://rebar3.org) (Erlang build & dependency tool)

## Running the Project Locally

Clone the repo:

```bash
git clone https://github.com/lukasniedh/erlspy.git
cd erlspy
```

Start the application:

```bash
rebar3 shell
```

Open the browser:

```
http://localhost:8080
```

## Future Work

- Docker image for easy deployment
- Improved web UI

## License

Licensed under the Apache License 2.0. See the `LICENSE` file for details.
