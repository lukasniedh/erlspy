%%%-------------------------------------------------------------------
%% @doc erlspy public API
%% @end
%%%-------------------------------------------------------------------

-module(erlspy_app).

-behaviour(application).

-export([start/2, stop/1]).

start(_StartType, _StartArgs) ->
    
    {ok, SupPid} = erlspy_sup:start_link(),

    Dispatch = cowboy_router:compile([
        {'_', [
            {"/",  cowboy_static, {priv_file, erlspy, "index.html"}},
            {"/static/[...]", cowboy_static, {priv_dir, erlspy, "static"}},
            {"/ws", erlspy_ws, []}
        ]}
    ]),

    {ok, _} = cowboy:start_clear(
        http_listener,
        [{port, 8080}],
        #{
            env => #{dispatch => Dispatch},
            idle_timeout => 600000     %% 10 minutes
        }
    ),
    {ok, SupPid}.


stop(_State) ->
    ok.

%% internal functions
