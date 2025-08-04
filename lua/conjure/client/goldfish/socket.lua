local _local_1_ = require("conjure.nfnl.module")
local autoload = _local_1_["autoload"]
local define = _local_1_["define"]
local a = autoload("conjure.nfnl.core")
local client = autoload("conjure.client")
local config = autoload("conjure.config")
local log = autoload("conjure.log")
local mapping = autoload("conjure.mapping")
local socket = autoload("conjure.remote.socket")
local str = autoload("conjure.nfnl.string")
local text = autoload("conjure.text")
local ts = autoload("conjure.tree-sitter")
local cmpl = autoload("conjure.client.goldfish.completions")
local M = define("conjure.client.goldfish.socket")
config.merge({client = {goldfish = {socket = {pipename = nil, host_port = nil, enable_completions = true}}}})
local cfg = config["get-in-fn"]({"client", "goldfish", "socket"})
local state
local function _2_()
  return {repl = nil}
end
state = client["new-state"](_2_)
M["buf-suffix"] = ".scm"
M["comment-prefix"] = "; "
local function with_repl_or_warn(f, _opts)
  local repl = state("repl")
  if (repl and ("connected" == repl.status)) then
    return f(repl)
  else
    return log.append({(M["comment-prefix"] .. "No REPL running")})
  end
end
local function format_message(msg)
  if msg.out then
    return text["split-lines"](msg.out)
  elseif msg.err then
    return text["prefixed-lines"](msg.err, M["comment-prefix"])
  else
    return {(M["comment-prefix"] .. "Empty result")}
  end
end
local function display_result(msg)
  local function _5_(_241)
    return ("" ~= _241)
  end
  return log.append(a.filter(_5_, format_message(msg)))
end
local function clean_input_code(code)
  local clean = str.trim(code)
  if not str["blank?"](clean) then
    return clean
  else
    return nil
  end
end
local function completions_enabled_3f()
  return cfg({"enable_completions"})
end
local function parse_goldfish_result(s)
  return {["done?"] = true, result = s, ["error?"] = false}
end
M["eval-str"] = function(opts)
  local function _7_(repl)
    local tmp_3_ = clean_input_code(opts.code)
    if (nil ~= tmp_3_) then
      local function _8_(msgs)
        if ((1 == a.count(msgs)) and ("" == a["get-in"](msgs, {1, "out"}))) then
          a["assoc-in"](msgs, {1, "out"}, (M["comment-prefix"] .. "Empty result"))
        else
        end
        if opts["on-result"] then
          opts["on-result"](str.join("\n", format_message(a.last(msgs))))
        else
        end
        if not opts["passive?"] then
          return a["run!"](display_result, msgs)
        else
          return nil
        end
      end
      return repl.send(tmp_3_, _8_, {["batch?"] = true})
    else
      return nil
    end
  end
  return with_repl_or_warn(_7_)
end
M["eval-file"] = function(opts)
  return M["eval-str"](a.assoc(opts, "code", ("(load \"" .. opts["file-path"] .. "\")")))
end
M["doc-str"] = function(opts)
  local function _13_(_241)
    return ("(documentation " .. _241 .. ")")
  end
  return M["eval-str"](a.update(opts, "code", _13_))
end
M.disconnect = function()
  local repl = state("repl")
  if repl then
    repl.destroy()
    a.assoc(repl, "status", "disconnected")
    return a.assoc(state(), "repl", nil)
  else
    return nil
  end
end
M.connect = function(_opts)
  M.disconnect()
  local pipename = cfg({"pipename"})
  local cfg_host_port = cfg({"host_port"})
  local host_port = cfg_host_port
  local function _15_()
    return log.append({(M["comment-prefix"] .. "Connected")})
  end
  local function _16_(msg, repl)
    display_result(msg)
    local function _17_()
    end
    return repl.send(",q\n", _17_)
  end
  return a.assoc(state(), "repl", socket.start({["parse-output"] = parse_goldfish_result, pipename = pipename, ["host-port"] = host_port, ["on-success"] = _15_, ["on-error"] = _16_, ["on-failure"] = M.disconnect, ["on-close"] = M.disconnect, ["on-stray-output"] = display_result}))
end
return M
