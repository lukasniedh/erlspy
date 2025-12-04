%%%-------------------------------------------------------------------
%% @doc Lobby server: manages available rooms.
%% @end
%%%-------------------------------------------------------------------

-module(lobby_server).

-behaviour(gen_server).

%% API
-export([
    start_link/0,
    create_room/1,
    list_rooms/0,
    join_room/2,
    room_info/1,
    start_game/1,
    propose_team/3,
    vote/3,
    play_mission_card/3,
    room_view/2,
    restart_game/1,
    register_client/3,
    send_chat/3,
    room_player_status/2
    ]).

%% gen_server callbacks
-export([init/1, handle_call/3, handle_cast/2,
         handle_info/2, terminate/2, code_change/3]).

-record(state, {
    rooms = #{}    %% #{RoomName => RoomPid}
}).

%%====================================================================
%% API
%%====================================================================

start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

create_room(RoomName) ->
    gen_server:call(?MODULE, {create_room, RoomName}).

list_rooms() ->
    gen_server:call(?MODULE, list_rooms).

join_room(RoomName, PlayerId) ->
    gen_server:call(?MODULE, {join_room, RoomName, PlayerId}).

room_info(RoomName) ->
    gen_server:call(?MODULE, {room_info, RoomName}).

start_game(RoomName) ->
    gen_server:call(?MODULE, {start_game, RoomName}).

propose_team(RoomName, LeaderId, Team) ->
    gen_server:call(?MODULE, {propose_team, RoomName, LeaderId, Team}).

vote(RoomName, PlayerId, Vote) ->
    gen_server:call(?MODULE, {vote, RoomName, PlayerId, Vote}).

play_mission_card(RoomName, PlayerId, Card) ->
    gen_server:call(?MODULE, {play_mission_card, RoomName, PlayerId, Card}).

room_view(RoomName, PlayerId) ->
    gen_server:call(?MODULE, {room_view, RoomName, PlayerId}).

restart_game(RoomName) ->
    gen_server:call(?MODULE, {restart_game, RoomName}).

register_client(RoomName, PlayerId, ClientPid) ->
    gen_server:cast(?MODULE, {register_client, RoomName, PlayerId, ClientPid}).

send_chat(RoomName, PlayerId, Text) ->
    gen_server:cast(?MODULE, {chat, RoomName, PlayerId, Text}).

room_player_status(RoomName, PlayerId) ->
    gen_server:call(?MODULE, {player_status, RoomName, PlayerId}).

%%====================================================================
%% gen_server callbacks
%%====================================================================

init([]) ->
    io:format("lobby_server starting~n"),
    {ok, #state{}}.

handle_call({create_room, RoomName}, _From, State = #state{rooms = Rooms}) ->
    case maps:is_key(RoomName, Rooms) of
        true ->
            {reply, {error, already_exists}, State};
        false ->
            {ok, Pid} = room_server:start_link(RoomName),
            NewRooms = Rooms#{RoomName => Pid},
            {reply, {ok, Pid}, State#state{rooms = NewRooms}}
    end;

handle_call(list_rooms, _From, State = #state{rooms = Rooms}) ->
    {reply, maps:keys(Rooms), State};

handle_call({join_room, RoomName, PlayerId}, _From, State = #state{rooms = Rooms}) ->
    case maps:get(RoomName, Rooms, undefined) of
        undefined ->
            {reply, {error, unknown_room}, State};
        RoomPid ->
            Reply = room_server:join(RoomPid, PlayerId),
            {reply, Reply, State}
    end;

handle_call({room_info, RoomName}, _From, State = #state{rooms = Rooms}) ->
    case maps:get(RoomName, Rooms, undefined) of
        undefined ->
            {reply, {error, unknown_room}, State};
        RoomPid ->
            Info = room_server:info(RoomPid),
            {reply, Info, State}
    end;

handle_call({start_game, RoomName}, _From, State = #state{rooms = Rooms}) ->
    case maps:get(RoomName, Rooms, undefined) of
        undefined ->
            {reply, {error, unknown_room}, State};
        RoomPid ->
            Reply = room_server:start_game(RoomPid),
            {reply, Reply, State}
    end;

handle_call({propose_team, RoomName, LeaderId, Team},
            _From,
            State = #state{rooms = Rooms}) ->
    case maps:get(RoomName, Rooms, undefined) of
        undefined ->
            {reply, {error, unknown_room}, State};
        RoomPid ->
            Reply = room_server:propose_team(RoomPid, LeaderId, Team),
            {reply, Reply, State}
    end;

handle_call({vote, RoomName, PlayerId, Vote},
            _From,
            State = #state{rooms = Rooms}) ->
    case maps:get(RoomName, Rooms, undefined) of
        undefined ->
            {reply, {error, unknown_room}, State};
        RoomPid ->
            Reply = room_server:vote(RoomPid, PlayerId, Vote),
            {reply, Reply, State}
    end;

handle_call({play_mission_card, RoomName, PlayerId, Card},
            _From,
            State = #state{rooms = Rooms}) ->
    case maps:get(RoomName, Rooms, undefined) of
        undefined ->
            {reply, {error, unknown_room}, State};
        RoomPid ->
            Reply = room_server:play_mission_card(RoomPid, PlayerId, Card),
            {reply, Reply, State}
    end;

handle_call({player_status, RoomName, PlayerId}, _From,
            State = #state{rooms = Rooms}) ->
    case maps:get(RoomName, Rooms, undefined) of
        undefined ->
            {reply, {error, unknown_room}, State};
        RoomPid ->
            PlayerStatus = room_server:player_status(RoomPid, PlayerId),
            {reply, PlayerStatus, State}
    end;

handle_call({room_view, RoomName, PlayerId}, _From,
            State = #state{rooms = Rooms}) ->
    case maps:get(RoomName, Rooms, undefined) of
        undefined ->
            {reply, {error, unknown_room}, State};
        RoomPid ->
            View = room_server:public_view(RoomPid, PlayerId),
            {reply, View, State}
    end;

handle_call({restart_game, RoomName}, _From, State = #state{rooms = Rooms}) ->
    case maps:get(RoomName, Rooms, undefined) of
        undefined ->
            {reply, {error, unknown_room}, State};
        RoomPid ->
            Reply = room_server:restart_game(RoomPid),
            {reply, Reply, State}
    end;

handle_call(_Request, _From, State) ->
    {reply, {error, unknown_call}, State}.

handle_cast({register_client, RoomName, PlayerId, ClientPid},
            State = #state{rooms = Rooms}) ->
    case maps:get(RoomName, Rooms, undefined) of
        undefined ->
            {noreply, State};
        RoomPid ->
            room_server:register_client(RoomPid, {PlayerId, ClientPid}),
            {noreply, State}
    end;

handle_cast({chat, RoomName, PlayerId, Text},
            State = #state{rooms = Rooms}) ->
    case maps:get(RoomName, Rooms, undefined) of
        undefined ->
            {noreply, State};
        RoomPid ->
            room_server:send_chat(RoomPid, {PlayerId, Text}),
            {noreply, State}
    end;

handle_cast(_Msg, State) ->
    {noreply, State}.

handle_info(_Info, State) ->
    {noreply, State}.

terminate(_Reason, _State) ->
    ok.

code_change(_OldVsn, State, _Extra) ->
    {ok, State}.
