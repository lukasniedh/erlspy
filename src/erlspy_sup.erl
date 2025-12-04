%%%-------------------------------------------------------------------
%% @doc erlspy top level supervisor.
%% @end
%%%-------------------------------------------------------------------

-module(erlspy_sup).

-behaviour(supervisor).

-export([start_link/0]).

-export([init/1]).

-define(SERVER, ?MODULE).

start_link() ->
    supervisor:start_link({local, ?SERVER}, ?MODULE, []).

%% sup_flags() = #{strategy => strategy(),         % optional
%%                 intensity => non_neg_integer(), % optional
%%                 period => pos_integer()}        % optional
%% child_spec() = #{id => child_id(),       % mandatory
%%                  start => mfargs(),      % mandatory
%%                  restart => restart(),   % optional
%%                  shutdown => shutdown(), % optional
%%                  type => worker(),       % optional
%%                  modules => modules()}   % optional
init([]) ->
    SupFlags = #{
        strategy => one_for_one,    %% If a child crashes, only restart that child.
        intensity => 5,             %% If a child crashes 5 times within 10 seconds,
        period => 10                %% then and only then the supervisor itself shuts down.
    },

    LobbyChild = #{
        id => lobby_server,
        start => {lobby_server, start_link, []},
        restart => permanent,
        shutdown => 5000,
        type => worker,
        modules => [lobby_server]
    },

    ChildSpecs = [LobbyChild],
    {ok, {SupFlags, ChildSpecs}}.

%% internal functions
