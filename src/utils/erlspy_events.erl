%%%-------------------------------------------------------------------
%%% Events produced by game transitions
%%%-------------------------------------------------------------------
-module(erlspy_events).

-include("erlspy_game.hrl").

-export([
    on_start/2,
    on_propose_team/4,
    on_vote/5,
    on_play_mission_card/5
]).

%% Game just started
on_start(_Game0, Game1) ->
    Roles    = Game1#game.roles,
    Leader   = erlspy_game:current_leader(Game1),
    Players  = Game1#game.players,
    Round    = Game1#game.round,
    Max      = Game1#game.max_players,
    TeamSize = erlspy_game:team_size_for_round(Round, Max),

    PerPlayerMsgs =
        lists:map(
          fun(P) ->
              Role = maps:get(P, Roles, unknown),
              Text = io_lib:format(
                       "Game started. Your role is ~p. Current leader is ~ts.",
                       [Role, fmt_player(Leader)]
                     ),
              {to_players, [P], Text}
          end,
          Players
        ),

    LeaderMsg =
        case Leader of
            undefined ->
                [];
            _ ->
                Text2 = io_lib:format(
                          "Select your team of ~B from: ~s.",
                          [TeamSize, fmt_players(Players)]
                        ),
                [{to_players, [Leader], Text2}]
        end,

    PerPlayerMsgs ++ LeaderMsg.

%% A team was proposed
on_propose_team(LeaderId, Team, _Game0, Game1) ->
    Round = Game1#game.round,
    Text =
        io_lib:format(
          "Leader ~ts proposed team for round ~B: ~s",
          [fmt_player(LeaderId), Round, fmt_players(Team)]
        ),
    [
      {to_all, Text},
      {to_all, "Please /vote yes|no on the proposed team."}
    ].

%% A player voted; NewPhase tells us if the vote finished
on_vote(PlayerId, Vote, Game0, Game1, NewPhase) ->
    OldPhase = Game0#game.phase,
    OldVotes = Game0#game.votes,
    Players  = Game1#game.players,

    %% Include the last vote into the map
    Votes1 = OldVotes#{PlayerId => Vote},

    case {OldPhase, NewPhase} of
        {voting, voting} ->
            %% Just acknowledge to the voter
            [
              {to_players,
               [PlayerId],
               io_lib:format("Your vote (~p) has been recorded.", [Vote])}
            ];

        {voting, _Other} ->
            %% Voting finished
            Approved = (NewPhase =:= mission),

            VoteList =
                [ io_lib:format("~ts: ~p", [fmt_player(P), maps:get(P, Votes1)]) ||
                  P <- Players ],
            VotesStr = string:join([ lists:flatten(V) || V <- VoteList ], ", "),

            ResultText =
                io_lib:format(
                  "Vote result: ~s. ~s",
                  [ case Approved of
                        true  -> "team approved";
                        false -> "team rejected"
                    end,
                    VotesStr
                  ]),

            Base = [{to_all, ResultText}],
            Extra =
                case {Approved, NewPhase} of
                    {false, team_proposal} ->
                        Leader   = erlspy_game:current_leader(Game1),
                        Round    = Game1#game.round,
                        Max      = Game1#game.max_players,
                        TeamSize = erlspy_game:team_size_for_round(Round, Max),
                        Text2 =
                            io_lib:format(
                              "You are the leader now. Propose ~B players: ~s.",
                              [TeamSize, fmt_players(Players)]
                            ),
                        [{to_players, [Leader], Text2}];

                    {true, mission} ->
                        Team = Game1#game.proposed_team,
                        Text3 =
                            io_lib:format(
                              "You're on the mission for round ~B. Play: /card success|fail.",
                              [Game1#game.round]
                            ),
                        [{to_players, Team, Text3}];

                    _ ->
                        []
                end,
            Base ++ Extra;

        _ ->
            []
    end.

%% A mission card was played; may or may not finish the mission
on_play_mission_card(PlayerId, Card, Game0, Game1, NewPhase) ->
    OldCards = Game0#game.mission_cards,
    _Cards1  = OldCards#{PlayerId => Card},
    Players  = Game1#game.players,

    case NewPhase of
        mission ->
            [
              {to_players, [PlayerId], "Your mission card has been recorded."}
            ];
        _Other ->
            %% Mission resolved
            [MissionEntry | _] = Game1#game.mission_log,
            Round     = maps:get(round, MissionEntry),
            Result    = maps:get(result, MissionEntry),
            FailCards = maps:get(fail_cards_played, MissionEntry),

            Text =
                io_lib:format(
                  "Mission ~B result: ~p (~B fail card(s)).",
                  [Round, Result, FailCards]
                ),

            Base = [{to_all, Text}],
            Extra =
                case Game1#game.phase of
                    finished ->
                        Winner = Game1#game.winner,
                        [{to_all,
                          io_lib:format("Game over. Winner: ~p.", [Winner])}];
                    team_proposal ->
                        Leader   = erlspy_game:current_leader(Game1),
                        Round1   = Game1#game.round,
                        Max      = Game1#game.max_players,
                        TeamSize = erlspy_game:team_size_for_round(Round1, Max),
                        Text2 =
                            io_lib:format(
                              "New round (~B). You are the leader. Propose ~B players: ~s.",
                              [Round1, TeamSize, fmt_players(Players)]
                            ),
                        [{to_players, [Leader], Text2}];
                    _ ->
                        []
                end,
            Base ++ Extra
    end.

%%%-------------------------------------------------------------------
%%% Formatting helpers (emoji-/Unicode-safe)
%%%-------------------------------------------------------------------

%% Single player id as UTF-8 text
fmt_player(undefined) ->
    "-";
fmt_player(P) when is_binary(P); is_list(P) ->
    lists:flatten(io_lib:format("~ts", [P]));
fmt_player(P) when is_atom(P) ->
    atom_to_list(P);
fmt_player(P) ->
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
