%%--------------------------------------------------------------------
%% erlspy_status.erl
%%--------------------------------------------------------------------
-module(erlspy_status).

-export([player_status/1]).

%% Input: View map from public_view/2
%% Output: IO list with short, compact status text
player_status(View) ->
    Phase      = maps:get(game_phase, View),
    Round      = maps:get(game_round, View),
    Role       = maps:get(your_role, View),
    Leader     = maps:get(leader, View),
    Players    = maps:get(players, View),
    MaxPlayers = maps:get(max_players, View),
    Spies      = maps:get(spies, View, []),
    Team       = maps:get(proposed_team, View, []),
    Winner     = maps:get(winner, View),
    FailsInRow = maps:get(failed_proposals_in_row, View, 0),
    MissionLog = maps:get(mission_log, View, []),

    CanPropose = maps:get(can_propose_team, View),
    CanVote    = maps:get(can_vote, View),
    CanPlay    = maps:get(can_play_card, View),
    TeamSize   = maps:get(team_size, View, 0),

    %% --- Base overview lines (always shown) ---
    Lines0 = [
        io_lib:format("Role: ~s",   [role_label(Role)]),
        io_lib:format("Phase: ~s",  [phase_label(Phase)]),
        io_lib:format("Round: ~B",  [Round]),
        io_lib:format("Leader: ~s", [fmt_player_opt(Leader)])
    ],

    %% Players: X/Y only in lobby
    Lines1 =
        case Phase of
            lobby ->
                Lines0 ++ [
                    io_lib:format("Players: ~B/~B", [length(Players), MaxPlayers])
                ];
            _ ->
                Lines0
        end,

    %% Rejected teams in a row only in team_proposal and voting
    Lines2 =
        case Phase of
            team_proposal ->
                Lines1 ++ [
                    io_lib:format("Rejected teams in row: ~B", [FailsInRow])
                ];
            voting ->
                Lines1 ++ [
                    io_lib:format("Rejected teams in row: ~B", [FailsInRow])
                ];
            _ ->
                Lines1
        end,

    % Show list of Players and required team size to leader
    Lines3 =
        case {Phase, CanPropose} of
            {team_proposal, true} ->
                Lines2 ++ [
                    io_lib:format("All players: ~s", [fmt_players(Players)]),
                    io_lib:format("Team size: ~B", [TeamSize])
                ];
            _ ->
                Lines2
        end,

    %% Only show spies if public_view says you may see them
    Lines4 =
        case Spies of
            [] -> Lines3;
            _  -> Lines3 ++ [
                    io_lib:format("Spies: ~s", [fmt_players(Spies)])
                  ]
        end,

    %% Only show team if relevant
    Lines5 =
        case Team of
            [] -> Lines4;
            _  -> Lines4 ++ [
                    io_lib:format("Team: ~s", [fmt_players(Team)])
                  ]
        end,

    %% Winner line only in finished phase
    Lines6 =
        case Phase of
            finished ->
                Lines5 ++ [io_lib:format("Winner: ~s", [winner_label(Winner)])];
            _ ->
                Lines5
        end,

    %% Mission log (compact) when non-empty
    Lines7 =
        case MissionLog of
            [] ->
                Lines6;
            _  ->
                Lines6 ++
                [
                    "Log:",
                    format_mission_log(MissionLog)
                ]
        end,

    %% Short "Actions" line from flags
    ActionsLine = io_lib:format("Actions: ~s",
                                [actions_label(Phase, CanPropose, CanVote, CanPlay)]),

    %% Join everything with newlines
    lists:join("\n", Lines7 ++ [ActionsLine]).

%%--------------------------------------------------------------------
%% Small helpers
%%--------------------------------------------------------------------

role_label(resistance) -> "RESISTANCE";
role_label(spy)        -> "SPY";
role_label(unknown)    -> "unknown".

phase_label(lobby)          -> "lobby";
phase_label(team_proposal)  -> "team proposal";
phase_label(voting)         -> "voting";
phase_label(mission)        -> "mission";
phase_label(finished)       -> "finished".

winner_label(none)       -> "-";
winner_label(resistance) -> "RESISTANCE";
winner_label(spies)      -> "SPIES".

%% Turn a single player id into a printable UTF-8 string
fmt_player(undefined) ->
    "-";
fmt_player(P) when is_binary(P); is_list(P) ->
    %% Treat as text (UTF-8 / Unicode list)
    lists:flatten(io_lib:format("~ts", [P]));
fmt_player(P) when is_atom(P) ->
    %% Atom name as chars
    atom_to_list(P);
fmt_player(P) ->
    %% Fallback for integers, tuples, etc.
    lists:flatten(io_lib:format("~p", [P])).

fmt_players([]) ->
    "-";
fmt_players(PlayerIds) ->
    lists:flatten(
      lists:join(
        ", ",
        [fmt_player(P) || P <- PlayerIds]
      )
    ).

fmt_player_opt(undefined) ->
    "-";
fmt_player_opt(P) ->
    fmt_player(P).

%% Actions line is very short & phase-driven
actions_label(lobby, _CanPropose, _CanVote, _CanPlay) ->
    "/start";

actions_label(finished, _CanPropose, _CanVote, _CanPlay) ->
    "/restart";

actions_label(team_proposal, true, _CanVote, _CanPlay) ->
    "/team player1, player2, player3";

actions_label(voting, _CanPropose, true, _CanPlay) ->
    "/vote yes|no";

actions_label(mission, _CanPropose, _CanVote, true) ->
    "/card success|fail";

actions_label(_, _CanPropose, _CanVote, _CanPlay) ->
    "-".

%%--------------------------------------------------------------------
%% Mission log formatting
%%--------------------------------------------------------------------

%% Mission log formatting: one entry per line
format_mission_log(Log) ->
    %% Sort by round ascending
    Sorted =
        lists:sort(
          fun(A, B) ->
              maps:get(round, A) < maps:get(round, B)
          end,
          Log
        ),
    lists:join(
      "\n",
      [ format_log_entry(E) || E <- Sorted ]
    ).

format_log_entry(Entry) ->
    R    = maps:get(round, Entry),
    Team = maps:get(team, Entry, []),
    F    = maps:get(fail_cards_played, Entry, 0),
    Res  = maps:get(result, Entry),
    io_lib:format("R~B (~p) F=~B team=[~s]",
                  [R, Res, F, fmt_players(Team)]).
