%%%-------------------------------------------------------------------
%%% WebSocket handler for ErlSpy (chat + game commands)
%%%-------------------------------------------------------------------
-module(erlspy_ws).

-behaviour(cowboy_websocket).

%% cowboy callbacks
-export([init/2, websocket_init/1,
         websocket_handle/2, websocket_info/2, terminate/3]).

-record(state, {
    player_id,
    room
}).

%%--------------------------------------------------------------------
%% HTTP -> WebSocket upgrade
%%--------------------------------------------------------------------
init(Req0, _Opts) ->
    Qs = cowboy_req:parse_qs(Req0),
    QsMap = maps:from_list(Qs),

    PlayerBin = maps:get(<<"player">>, QsMap, <<"">>),
    Player    = list_to_atom(binary_to_list(PlayerBin)),

    %% Room from query is just a default; can be overridden by /join
    RoomBin = maps:get(<<"room">>, QsMap, <<"">>),
    Room    = binary_to_list(RoomBin),

    State = #state{
        player_id = Player,
        room      = Room
    },

    {cowboy_websocket, Req0, State, #{
        idle_timeout => 600000    %% 10 minutes for this websocket
    }}.


websocket_init(State) ->
    {ok, State}.

%%--------------------------------------------------------------------
%% Handle messages FROM browser (websocket frames)
%%--------------------------------------------------------------------

websocket_handle({text, JsonBin},
                 State = #state{
                             player_id = Player,
                             room      = CurrentRoom}) ->
    case safe_decode(JsonBin) of
        {ok, Map} ->
            handle_json(Map, Player, CurrentRoom, State);
        error ->
            %% Invalid JSON or wrong shape -> ignore this frame
            io:format("Bad JSON frame: ~p~n", [JsonBin]),
            {ok, State}
    end;


websocket_handle(_Frame, State) ->
    {ok, State}.

%%--------------------------------------------------------------------
%% Handle messages FROM Erlang world (room_server etc.)
%%--------------------------------------------------------------------
websocket_info({system, Text}, State) ->
    Json = jsx:encode(#{
        type => <<"system">>,
        text => list_to_binary(Text)
    }),
    {reply, {text, Json}, State};

websocket_info({chat, From, Text}, State) ->
    Json = jsx:encode(#{
              type => <<"chat">>,
              from => format_from(From),
              text => list_to_binary(Text)
          }),
    {reply, {text, Json}, State};
websocket_info(_Other, State) ->
    %% Ignore other messages
    {ok, State}.

safe_decode(Bin) when is_binary(Bin) ->
    try jsx:decode(Bin, [return_maps]) of
        Map when is_map(Map) ->
            {ok, Map};
        _Other ->
            error
    catch
        _:_Reason ->
            error
    end;
safe_decode(_) ->
    error.

handle_json(#{<<"type">> := <<"create">>, <<"room">> := RoomBin},
            Player, _CurrentRoom, State) ->
    Room = binary_to_list(RoomBin),
    Reply = lobby_server:create_room(Room),
    case Reply of
        {ok, _Pid} ->
            %% creator automatically joins
            case lobby_server:join_room(Room, Player) of
                ok ->
                    _ = lobby_server:register_client(Room, Player, self()),
                    send_system(
                      io_lib:format("Room ~s created and joined.", [Room]),
                      State#state{room = Room}
                    );
                {error, Details} ->
                    send_error(Details, State);
                Other ->
                    send_error(Other, State)
            end;
        {error, Details} ->
            send_error(Details, State);
        Other ->
            send_error(Other, State)
    end;

handle_json(#{<<"type">> := <<"join">>, <<"room">> := RoomBin},
            Player, _CurrentRoom, State) ->
    Room = binary_to_list(RoomBin),
    Reply = lobby_server:join_room(Room, Player),
    case Reply of
        ok ->
            _ = lobby_server:register_client(Room, Player, self()),
            send_system(
              io_lib:format("Joined room ~s.", [Room]),
              State#state{room = Room}
            );

        {error, already_in_room} ->
            %% Treat this as a reconnect: don't try to add to players,
            %% just re-register this websocket for that PlayerId.
            _ = lobby_server:register_client(Room, Player, self()),
            send_system(
              io_lib:format("Reconnected to room ~s.", [Room]),
              State#state{room = Room}
            );

        {error, Details} ->
            send_error(Details, State);

        Other ->
            send_error(Other, State)
    end;

handle_json(#{<<"type">> := <<"start">>},
            _Player, CurrentRoom, State) ->
    Reply = lobby_server:start_game(CurrentRoom),
    case Reply of
        ok ->
            {ok, State};
        {error, Details} ->
            send_error(Details, State);
        Other ->
            send_error(Other, State)
    end;

handle_json(#{<<"type">> := <<"restart">>},
            _Player, CurrentRoom, State) ->
    Reply = lobby_server:restart_game(CurrentRoom),
    case Reply of
        ok ->
            {ok, State};
        {error, Details} ->
            send_error(Details, State);
        Other ->
            send_error(Other, State)
    end;


handle_json(#{<<"type">> := <<"chat">>, <<"text">> := TextBin},
            Player, CurrentRoom, State) ->
    Text = binary_to_list(TextBin),
    _ = lobby_server:send_chat(CurrentRoom, Player, Text),
    {ok, State};

handle_json(#{<<"type">> := <<"vote">>, <<"vote">> := VoteBin},
            Player, CurrentRoom, State) ->
    Vote =
        case VoteBin of
            <<"yes">> -> yes;
            <<"no">>  -> no;
            _         -> invalid
        end,
    case Vote of
        invalid ->
            send_system("Usage: /vote yes|no", State);
        _ ->
            Reply = lobby_server:vote(CurrentRoom, Player, Vote),
            case Reply of
                ok ->
                    {ok, State};
                {error, Details} ->
                    send_error(Details, State);
                Other ->
                    send_error(Other, State)
            end
    end;


handle_json(#{<<"type">> := <<"team">>, <<"team">> := TeamList},
            Player, CurrentRoom, State) ->
    Team = [ list_to_atom(binary_to_list(N)) || N <- TeamList ],
    Reply = lobby_server:propose_team(CurrentRoom, Player, Team),
    case Reply of
        ok ->
            {ok, State};
        {error, Details} ->
            send_error(Details, State);
        Other ->
            %% unexpected shape, still show something
            send_error(Other, State)
    end;

handle_json(#{<<"type">> := <<"card">>, <<"card">> := CardBin},
            Player, CurrentRoom, State) ->
    Card =
        case CardBin of
            <<"success">> -> success;
            <<"fail">>    -> fail;
            _             -> invalid
        end,
    case Card of
        invalid ->
            send_system("Usage: /card success|fail", State);
        _ ->
            Reply = lobby_server:play_mission_card(CurrentRoom, Player, Card),
            case Reply of
                ok ->
                    {ok, State};
                {error, Details} ->
                    send_error(Details, State);
                Other ->
                    send_error(Other, State)
            end
    end;


handle_json(#{<<"type">> := <<"view">>},
            Player, CurrentRoom, State) ->
    Reply = lobby_server:room_view(CurrentRoom, Player),
    JsonReply = jsx:encode(#{type => <<"view">>, data => Reply}),
    {reply, {text, JsonReply}, State};

handle_json(#{<<"type">> := <<"status">>},
            Player, CurrentRoom, State) ->
    Reply = lobby_server:room_player_status(CurrentRoom, Player),
    JsonReply = jsx:encode(#{
        type => <<"status">>,
        text => list_to_binary(Reply)
    }),
    {reply, {text, JsonReply}, State};

handle_json(_Unknown, _Player, _CurrentRoom, State) ->
    %% Unknown type -> ignore
    {ok, State}.

send_system(Text, State) ->
    Json = jsx:encode(#{
        type => <<"system">>,
        text => list_to_binary(Text)
    }),
    {reply, {text, Json}, State}.

send_error(Details, State) ->
    Text = io_lib:format("Error: ~p", [Details]),
    send_system(Text, State).

terminate(Reason, _Req, State) ->
    io:format("~n[WS terminate] reason=~p state=~p~n", [Reason, State]),
    ok.

format_from(system) ->
    <<"system">>;
format_from(Atom) when is_atom(Atom) ->
    list_to_binary(atom_to_list(Atom));
format_from(Other) ->
    list_to_binary(io_lib:format("~p", [Other])).
