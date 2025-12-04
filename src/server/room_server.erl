%%%-------------------------------------------------------------------
%% @doc One room: holds room name and joined players.
%% @end
%%%-------------------------------------------------------------------

-module(room_server).

-behaviour(gen_server).

-include("erlspy_game.hrl").

%% API
-export([
    start_link/1,
    join/2,
    info/1,
    start_game/1,
    propose_team/3,
    vote/3,
    play_mission_card/3,
    public_view/2,
    restart_game/1,
    register_client/2,
    send_chat/2,
    player_status/2
    ]).

%% gen_server callbacks
-export([init/1, handle_call/3, handle_cast/2,
         handle_info/2, terminate/2, code_change/3]).

-record(state, {
    name,               %% room name (string or atom)
    game = undefined,
    clients = #{}       %% #{PlayerId => ClientPid}
}).

%%====================================================================
%% API
%%====================================================================

start_link(RoomName) ->
    gen_server:start_link(?MODULE, RoomName, []).

join(RoomPid, PlayerId) ->
    gen_server:call(RoomPid, {join, PlayerId}).

%% Get current room state (for debugging)
info(RoomPid) ->
    gen_server:call(RoomPid, info).

start_game(RoomPid) ->
    gen_server:call(RoomPid, start_game).

propose_team(RoomPid, LeaderId, Team) ->
    gen_server:call(RoomPid, {propose_team, LeaderId, Team}).

vote(RoomPid, PlayerId, Vote) ->
    gen_server:call(RoomPid, {vote, PlayerId, Vote}).

play_mission_card(RoomPid, PlayerId, Card) ->
    gen_server:call(RoomPid, {play_mission_card, PlayerId, Card}).

public_view(RoomPid, PlayerId) ->
    gen_server:call(RoomPid, {public_view, PlayerId}).

player_status(RoomPid, PlayerId) ->
    gen_server:call(RoomPid, {player_status, PlayerId}).

restart_game(RoomPid) ->
    gen_server:call(RoomPid, restart_game).

register_client(RoomPid, {PlayerId, ClientPid}) ->
    gen_server:cast(RoomPid, {register_client, PlayerId, ClientPid}).

send_chat(RoomPid, {PlayerId, Text}) ->
    gen_server:cast(RoomPid, {chat, PlayerId, Text}).

%%====================================================================
%% gen_server callbacks
%%====================================================================

init(RoomName) ->
    io:format("room_server ~p starting~n", [RoomName]),
    Game = #game{max_players = 5},
    {ok, #state{name = RoomName, game = Game}}.

handle_call({join, PlayerId}, _From, State = #state{game = Game0}) ->
    #game{players = Players0, max_players = Max} = Game0,
    case lists:member(PlayerId, Players0) of
        true ->
            {reply, {error, already_in_room}, State};

        false when length(Players0) >= Max ->
            {reply, {error, room_full}, State};

        false ->
            Players1 = [PlayerId | Players0],
            Game1 = Game0#game{players = Players1},
            {reply, ok, State#state{game = Game1}}
    end;

handle_call(info, _From, State = #state{game = Game}) ->
    Info = #{
        players => Game#game.players,
        game_phase => Game#game.phase,
        roles => Game#game.roles,
        player_count => length(Game#game.players),
        max_players => Game#game.max_players,
        proposed_team => Game#game.proposed_team,
        votes => Game#game.votes,
        game_round => Game#game.round,
        leader => erlspy_game:current_leader(Game),
        reject_count => Game#game.rejected_proposals_in_row,
        mission_cards => Game#game.mission_cards,
        mission_log => Game#game.mission_log,
        winner => Game#game.winner
        },

    {reply, Info, State};

handle_call(start_game, _From, State = #state{game = Game0, clients = Clients}) ->
    case erlspy_game:start(Game0) of
        {ok, Game1} ->
            Events = erlspy_events:on_start(Game0, Game1),
            erlspy_notify:send_events(Events, Clients),
            {reply, ok, State#state{game = Game1}};
        {error, Reason} ->
            {reply, {error, Reason}, State}
    end;

handle_call({propose_team, LeaderId, Team}, _From,
            State = #state{game = Game0, clients = Clients}) ->
    case erlspy_game:propose_team(Game0, LeaderId, Team) of
        {ok, Game1} ->
            Events = erlspy_events:on_propose_team(LeaderId, Team, Game0, Game1),
            erlspy_notify:send_events(Events, Clients),
            {reply, ok, State#state{game = Game1}};
        {error, Reason} ->
            {reply, {error, Reason}, State}
    end;

handle_call({vote, PlayerId, Vote}, _From,
            State = #state{game = Game0, clients = Clients}) ->
    case erlspy_game:vote(Game0, PlayerId, Vote) of
        {ok, Game1} ->
            NewPhase = Game1#game.phase,
            Events = erlspy_events:on_vote(PlayerId, Vote, Game0, Game1, NewPhase),
            erlspy_notify:send_events(Events, Clients),
            {reply, ok, State#state{game = Game1}};
        {error, Reason} ->
            {reply, {error, Reason}, State}
    end;

handle_call({play_mission_card, PlayerId, Card}, _From,
            State = #state{game = Game0, clients = Clients}) ->
    case erlspy_game:play_mission_card(Game0, PlayerId, Card) of
        {ok, Game1} ->
            NewPhase = Game1#game.phase,
            Events = erlspy_events:on_play_mission_card(
                       PlayerId, Card, Game0, Game1, NewPhase),
            erlspy_notify:send_events(Events, Clients),
            {reply, ok, State#state{game = Game1}};
        {error, Reason} ->
            {reply, {error, Reason}, State}
    end;

handle_call({player_status, PlayerId}, _From,
            State = #state{game = Game}) ->
    Players = Game#game.players,
    case lists:member(PlayerId, Players) of
        false ->
            {reply, {error, not_in_room}, State};
        true ->
            PlayerStatus = erlspy_game:player_status(Game, PlayerId),
            {reply, PlayerStatus, State}
    end;

handle_call({public_view, PlayerId}, _From,
            State = #state{game = Game}) ->
    Players = Game#game.players,
    case lists:member(PlayerId, Players) of
        false ->
            {reply, {error, not_in_room}, State};
        true ->
            View = erlspy_game:public_view(Game, PlayerId),
            {reply, View, State}
    end;

handle_call(restart_game, _From, State = #state{game = Game0, clients = Clients}) ->
    case erlspy_game:restart(Game0) of
        {ok, Game1} ->
            Events = erlspy_events:on_start(Game0, Game1),
            erlspy_notify:send_events(Events, Clients),
            {reply, ok, State#state{game = Game1}};
        {error, Reason} ->
            {reply, {error, Reason}, State}
    end;

handle_call(_Req, _From, State) ->
    {reply, {error, unknown_call}, State}.

handle_cast({register_client, PlayerId, ClientPid},
            State = #state{clients = Clients}) ->
    NewClients =
        case maps:get(PlayerId, Clients, undefined) of
            undefined ->
                %% First time we see this player
                Clients#{PlayerId => ClientPid};

            OldPid ->
                case erlang:is_process_alive(OldPid) of
                    true ->
                        %% Someone is already connected as this player.
                        %% Refuse takeover
                        ClientPid ! {system, "name_in_use"},
                        Clients;
                    false ->
                        %% Old pid is dead -> allow reconnect
                        Clients#{PlayerId => ClientPid}
                end
        end,
    {noreply, State#state{clients = NewClients}};


handle_cast({chat, PlayerId, Text},
            State = #state{clients = Clients}) ->
    lists:foreach(
      fun({_Id, Pid}) ->
          Pid ! {chat, PlayerId, Text}
      end,
      maps:to_list(Clients)
    ),
    {noreply, State};

handle_cast(_Msg, State) ->
    {noreply, State}.

handle_info(_Info, State) ->
    {noreply, State}.

terminate(_Reason, _State) ->
    ok.

code_change(_OldVsn, State, _Extra) ->
    {ok, State}.
