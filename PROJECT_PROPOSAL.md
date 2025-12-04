# Project Proposal: ErlSpy &ndash; A Chat-Based Multiplayer Game in Erlang

**Seminar:** Programming Languages and Paradigms  
**Date:** 2. November 2025

## Description

A chat based implementation of the multiplayer social deduction game [The Resistance](<https://en.wikipedia.org/wiki/The_Resistance_(game)>). Players connect to a chatroom that also acts as a game lobby, and play through different game phases (role assignment, team proposals, voting, missions) via text commands.

## Motivation

Erlang is designed for concurrency, fault tolerance, and message passing, making it ideal for a real-time chat and multiplayer game. Each player, chatroom, and game instance can run as its own Erlang process. This project should demonstrate Erlang's strengths in a fun and interactive way.

## Key Language Features

- Concurrency and Message Passing: [https://www.erlang.org/doc/system/conc_prog.html#message-passing](https://www.erlang.org/doc/system/conc_prog.html#message-passing)
- Fault Tolerance with Supervision Trees: [https://www.erlang.org/doc/system/sup_princ.html](https://www.erlang.org/doc/system/sup_princ.html)
- Distributed Erlang: [https://www.erlang.org/doc/system/distributed.html](https://www.erlang.org/doc/system/distributed.html)

## System Design

The Idea is to have the following components/processes:

- lobby_server: manages available rooms and creates new ones
- room_supervisor: handles the chat and game for one room
  - chat_server: handles player-to-player chat
  - game_server: manages game state, phases and logic
- player_client: represents a connected player, communicates with the chat and game server
- connection/message_transport: some kind of supervisor that handles connections between player and server nodes. This is the part, where the scope of the project becomes flexible.

## Scope

Must-haves are the baseline; the goal is to also implement nice-to-haves. If time permits, I may incorporate selected out-of-scope features.

**Must-haves**

- Local multiplayer game
- Working chat and full game flow (join, roles, votes, missions)

**Nice-to-haves**

- Online multiplayer:
  - over TCP/IP sockets -> this is how Erlang can connect distributed nodes
  - or over Websockets and static Website/Webapp

**Out-of-scope**

- Fancy GUI
- full web frontend
- complex authentication

## Challenge and Mitigations

The main challenge will be the networking and process communication, especially handling disconnections and distributed coordination. Erlang's native distribution model and supervision trees should help with this. If networking becomes too complex, a fallback could be to run multiple Erlang nodes locally to demonstrate distributed message passing and concurrency.
