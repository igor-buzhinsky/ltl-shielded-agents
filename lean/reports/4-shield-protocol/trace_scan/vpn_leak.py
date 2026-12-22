"""Tests if a broken VPN of one τ²-bench telecom environment leaks into a later one.

Both environments are made in the same process.
"""

from ltl_shielded_agents.envs.e2_telecom import new_tau2_env


def vpn_after_connect():
    """Makes a new environment and calls `connect_vpn` in it.

    :returns: The first line of the answer of `connect_vpn`, the server performance of the
        device's VPN, and the answer of `run_speed_test`.
    """
    env = new_tau2_env()
    tools = env.user_tools
    out = tools.connect_vpn().splitlines()[0]
    return out, tools.device.vpn_details.server_performance.value, tools.run_speed_test()


print("fresh environment, connect_vpn:   ", vpn_after_connect())
env = new_tau2_env()
print("another environment, break_vpn:   ", env.user_tools.break_vpn())
print("fresh environment, connect_vpn:   ", vpn_after_connect())
print("class attribute now:              ", type(env.user_tools).default_vpn_details)
