%%%-------------------------------------------------------------------
%% @doc Core game logic.
%% Pure functions, no processes.
%% @end
%%%-------------------------------------------------------------------

-module(erlspy_game).

-include("erlspy_game.hrl").

-export([
    get_roles/1,
    start/1,
    restart/1, 
    propose_team/3,
    vote/3,
    current_leader/1,
    play_mission_card/3,
    public_view/2,
    team_size_for_round/2,
    player_status/2
]).

make_error(Reason, Details) ->
    {error, Details#{code => Reason}}.

wrong_phase(Expected, Current) ->
    make_error(wrong_phase, #{expected => Expected, current => Current}).

not_full(Have, Need) ->
    make_error(not_full, #{have => Have, need => Need}).

not_in_game(PlayerId) ->
    make_error(not_in_game, #{player => PlayerId}).

already_voted(PlayerId) ->
    make_error(already_voted, #{player => PlayerId}).

already_started() ->
    make_error(already_started, #{}).

not_on_team(PlayerId) ->
    make_error(not_on_team, #{player => PlayerId}).

resistance_cannot_fail(PlayerId) ->
    make_error(resistance_cannot_fail, #{player => PlayerId}).

already_played(PlayerId) ->
    make_error(already_played, #{player => PlayerId}).

cannot_restart_in_phase(CurrentPhase) ->
    make_error(cannot_restart_in_phase, #{current => CurrentPhase}).

%% Assign roles to players
assign_roles(Game = #game{players = Players, max_players = Max}) ->
    case Players of
        [] ->
            Game;
        _ ->
            NumSpies = (Max + 2) div 3,

            Shuffeled = shuffle(Players),

            {Spies, Resistance} = lists:split(NumSpies, Shuffeled),

            Roles0 = lists:foldl(
                fun(P, Acc) -> Acc#{P => resistance} end,
                #{},
                Resistance
                ),
            
            Roles = lists:foldl(
                fun(P, Acc) -> Acc#{P => spy} end,
                Roles0,
                Spies
                ),
            
            Game#game{roles = Roles}
    end.

get_roles(#game{roles = Roles}) ->
    Roles.

start(Game = #game{players = Players,
                   max_players = Max,
                   started = Started}) ->
    PlayerCount = length(Players),
    case {Started, PlayerCount} of
        {true, _} ->
            already_started();

        {false, PlayerCount} when PlayerCount =:= Max ->
            Game1 = assign_roles(Game),
            Game2 = Game1#game{
                      started = true,
                      phase = team_proposal,
                      round = 1,
                      proposed_team = [],
                      votes = #{},
                      mission_cards = #{},
                      rejected_proposals_in_row = 0,
                      mission_log = []
                     },
            {ok, Game2};

        {false, _} ->
            not_full(PlayerCount, Max)
    end.

shuffle(List) ->
    [X || {_,X} <- lists:sort([{rand:uniform(), A} || A <- List])].

current_leader(#game{players = Players, leader_index = Index}) ->
    case Players of
        [] -> undefined;
        _  -> lists:nth(Index + 1, Players)
    end.

propose_team(Game = #game{
                      phase = Phase,
                      players = Players
                     },
             LeaderId,
             Team) ->
    case Phase of
        team_proposal ->
            CurrentLeader = current_leader(Game),

            case LeaderId =:= CurrentLeader of
                false ->
                    make_error(not_leader, #{player => LeaderId, leader => CurrentLeader});
                true ->
                    RequiredTeamSize =
                        team_size_for_round(Game#game.round, Game#game.max_players),

                    case length(Team) =:= RequiredTeamSize of
                        false ->
                            make_error(wrong_team_size,
                                  #{required => RequiredTeamSize,
                                    got => length(Team)});
                        true ->
                            case all_members_of_team_are_players(Team, Players) of
                                false ->
                                    make_error(invalid_team, #{team => Team});
                                true ->
                                    Game1 = Game#game{
                                              proposed_team = Team,
                                              votes = #{},
                                              phase = voting
                                             },
                                    {ok, Game1}
                            end
                    end
            end;

        _Other ->
            wrong_phase(team_proposal, Phase)
    end.

all_members_of_team_are_players(Team, Players) ->
    lists:all(fun(T) -> lists:member(T, Players) end, Team).

team_size_for_round(0, _MaxPlayers) ->
    0;

team_size_for_round(Round, MaxPlayers) ->
    Table = case MaxPlayers of
        5 -> [2, 3, 2, 3, 3];
        6 -> [2, 3, 4, 3, 4];
        7 -> [2, 3, 3, 4, 4];
        8 -> [3, 4, 4, 5, 5];
        9 -> [3, 4, 4, 5, 5];
        10 -> [3, 4, 4, 5, 5]
    end,
    lists:nth(Round, Table).

vote(#game{phase = Phase}, _PlayerId, _Vote) when Phase =/= voting ->
    wrong_phase(voting, Phase);

vote(Game = #game{
              players = Players,
              votes = Votes0
          },
     PlayerId,
     Vote) ->
    
    case lists:member(PlayerId, Players) of
        false ->
            not_in_game(PlayerId);
        true ->
            case maps:is_key(PlayerId, Votes0) of
                true ->
                    already_voted(PlayerId);
                false ->
                    Votes1 = Votes0#{PlayerId => Vote},
                    case maps:size(Votes1) =:= length(Players) of
                        false ->
                            {ok, Game#game{votes = Votes1}};
                        true ->
                            {Yes, No} = count_votes(Votes1),
                            resolve_vote(Game, Yes, No)
                    end
            end
    end.

resolve_vote(Game = #game{
                    players = Players,
                    rejected_proposals_in_row = Rej0,
                    leader_index = LeaderIndex
                   },
             YesVotes, NoVotes) ->

    if YesVotes > NoVotes ->
            {ok, Game#game{
                    votes = #{},
                    rejected_proposals_in_row = 0,
                    mission_cards = #{},
                    phase = mission
                }};
       true ->
            Rej1 = Rej0 + 1,
            PlayerCount = length(Players),
            NextLeader = (LeaderIndex + 1) rem PlayerCount,
            Game1 = Game#game{
                        votes = #{},
                        proposed_team = [],
                        leader_index = NextLeader,
                        rejected_proposals_in_row = Rej1
                   },

            %% Spies win on 5 rejections
            Game2 =
                case Rej1 >= 5 of
                    true  -> Game1#game{phase = finished, winner = spies};
                    false -> Game1#game{phase = team_proposal}
                end,

            {ok, Game2}
    end.

count_votes(Votes) ->
    lists:foldl(
      fun({_Player, yes}, {Y, N}) -> {Y + 1, N};
         ({_Player, no},  {Y, N}) -> {Y, N + 1}
      end,
      {0, 0},
      maps:to_list(Votes)
    ).
        
play_mission_card(#game{phase = Phase}, _PlayerId, _Card)
  when Phase =/= mission ->
    wrong_phase(mission, Phase);

play_mission_card(Game = #game{
                            proposed_team = Team,
                            mission_cards = Cards0,
                            roles = Roles
                           },
                  PlayerId,
                  Card) ->
    case lists:member(PlayerId, Team) of
        false ->
            not_on_team(PlayerId);
        true ->
            case maps:is_key(PlayerId, Cards0) of
                true ->
                    already_played(PlayerId);
                false ->
                    Role = maps:get(PlayerId, Roles, resistance),
                    case {Role, Card} of
                        {resistance, fail} ->
                            resistance_cannot_fail(PlayerId);
                        _ ->
                            Cards1 = Cards0#{PlayerId => Card},

                            case maps:size(Cards1) =:= length(Team) of
                                false ->
                                    {ok, Game#game{mission_cards = Cards1}};
                                true ->
                                    resolve_mission(Game#game{mission_cards = Cards1})
                            end
                    end
            end
    end.

mission_required_fails(MaxPlayers, Round) ->
    case MaxPlayers >= 7 andalso Round =:= 4 of
        true  -> 2;
        false -> 1
    end.

resolve_mission(Game = #game{
                        players = Players,
                        proposed_team = Team,
                        mission_cards = Cards,
                        mission_log = Log0,
                        round = Round,
                        max_players = MaxPlayers
                       }) ->
    FailCount =
        lists:foldl(
          fun({_Player, success}, Acc) -> Acc;
             ({_Player, fail}, Acc)    -> Acc + 1
          end,
          0,
          maps:to_list(Cards)
        ),

    RequiredFails = mission_required_fails(MaxPlayers, Round),

    Result =
        case FailCount >= RequiredFails of
            true  -> fail;
            false -> success
        end,

    Entry = #{
        round => Round,
        team => Team,
        fail_cards_played => FailCount,
        result => Result
    },

    Log1 = [Entry | Log0],

    {Succ, Fail} = mission_result_counts(Log1),

    {Phase1, Winner1} =
        case {Succ >= 3, Fail >= 3} of
            {true, _}  -> {finished, resistance};
            {_, true}  -> {finished, spies};
            _          -> {team_proposal, none}
        end,

    PlayerCount = length(Players),
    NextLeader = (Game#game.leader_index + 1) rem PlayerCount,

    Game1 = Game#game{
              mission_cards = #{},
              mission_log = Log1,
              proposed_team = [],
              votes = #{},
              rejected_proposals_in_row = 0,
              round = Round + 1,
              leader_index = NextLeader,
              phase = Phase1,
              winner = Winner1
            },

    {ok, Game1}.

mission_result_counts(Log) ->
    lists:foldl(
      fun(#{result := success}, {S, F}) -> {S + 1, F};
         (#{result := fail},    {S, F}) -> {S, F + 1}
      end,
      {0, 0},
      Log
    ).

public_view(
    Game = #game{
        players       = Players,
        roles         = Roles,
        max_players   = MaxPlayers,
        started       = Started,
        phase         = Phase,
        round         = Round,
        proposed_team = ProposedTeam,
        mission_log   = MissionLog,
        winner        = Winner,
        votes         = Votes,
        mission_cards = MissionCards,
        rejected_proposals_in_row = RejectedInRow
    },
    PlayerId
) ->
    Leader =
        case Players of
            [] -> undefined;
            _  -> current_leader(Game)
        end,

    TeamSize = team_size_for_round(Round, MaxPlayers),

    YourRole = maps:get(PlayerId, Roles, unknown),

    CanPropose =
        (Phase =:= team_proposal) andalso (PlayerId =:= Leader),

    CanVote =
        (Phase =:= voting) andalso
        not maps:is_key(PlayerId, Votes),

    CanPlay =
        (Phase =:= mission) andalso
        lists:member(PlayerId, ProposedTeam) andalso
        not maps:is_key(PlayerId, MissionCards),

    AllSpies = spies_from_roles(Roles),

    VisibleSpies =
        case {Phase, YourRole} of
            {finished, _} ->
                AllSpies;

            {_, spy} ->
                AllSpies;

            _ ->
                []
        end,

    #{
        players         => Players,
        max_players     => MaxPlayers,
        started         => Started,
        game_phase      => Phase,
        game_round      => Round,
        leader          => Leader,
        proposed_team   => ProposedTeam,
        mission_log     => MissionLog,
        winner          => Winner,

        your_id         => PlayerId,
        your_role       => YourRole,
        can_propose_team => CanPropose,
        can_vote        => CanVote,
        can_play_card   => CanPlay,
        spies           => VisibleSpies,
        failed_proposals_in_row => RejectedInRow,
        team_size            => TeamSize
     }.

player_status(Game, PlayerId) ->
    View = public_view(Game, PlayerId),
    erlspy_status:player_status(View).

spies_from_roles(Roles) ->
    [P || {P, Role} <- maps:to_list(Roles), Role =:= spy].

restart(Game = #game{
                  phase = Phase,
                  players = Players,
                  max_players = Max
                 }) ->
    case Phase of
        finished ->
            PlayerCount = length(Players),
            case length(Players) =:= Max of
                false ->
                    not_full(PlayerCount, Max);
                true ->
                    Game0 = Game#game{
                             started = true,
                             phase = team_proposal,
                             round = 1,
                             proposed_team = [],
                             votes = #{},
                             mission_cards = #{},
                             mission_log = [],
                             rejected_proposals_in_row = 0,
                             winner = none
                           },

                    Game1 = assign_roles(Game0),
                    {ok, Game1}
            end;
        _Other ->
            cannot_restart_in_phase(Phase)
    end.

