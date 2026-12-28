# ~300 tools, too many names to carry in every session: import this only while
# Vercel is needed.
_: let
  tool = name: "mcp__plugin_claude-code-home-manager_vercel__${name}";

  # Denied by verb prefix rather than tool name, so a new tool that shares a verb
  # is covered without an edit.
  deniedVerbs = [
    "accept"
    "approve"
    "authorize"
    "buy"
    "cancel"
    "complete"
    "create"
    "delete"
    "edit"
    "invalidate"
    "issue"
    "patch"
    "pause"
    "put"
    "replace"
    "request"
    "restore"
    "revoke"
    "start"
    "unpause"
    "update"
    "upsert"
  ];
in {
  programs.claude-code = {
    mcpServers.vercel = {
      type = "http";
      url = "https://mcp.vercel.com";
    };

    settings.permissions = {
      # `get_*` is deliberately NOT a single glob: get_access_to_vercel_url reads
      # like a getter but returns a bypass for a protected deployment, so it is
      # left to be considered per call.
      allow = map tool [
        "get_agent_run*"
        "get_check*"
        "get_deployment*"
        "get_domain_*"
        # get_project is enumerated rather than globbed: get_project_env returns
        # environment variable values and get_project_token returns an access
        # token, both of which a get_project* glob would allow.
        "get_project"
        "get_project_check"
        "get_project_trace"
        "get_purchase_*"
        "get_runtime_*"
        "get_toolbar_*"
        "get_webhook*"
        "list_*"
        "search_*"
        "web_fetch_*"
      ];
      deny = map (verb: tool "${verb}_*") deniedVerbs;
    };
  };
}
