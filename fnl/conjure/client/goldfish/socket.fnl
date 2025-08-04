(local {: autoload : define} (require :conjure.nfnl.module))
(local a (autoload :conjure.nfnl.core))
(local client (autoload :conjure.client))
(local config (autoload :conjure.config))
(local log (autoload :conjure.log))
(local mapping (autoload :conjure.mapping))
(local socket (autoload :conjure.remote.socket))
(local str (autoload :conjure.nfnl.string))
(local text (autoload :conjure.text))
(local ts (autoload :conjure.tree-sitter))
(local cmpl (autoload :conjure.client.goldfish.completions))

(local M (define :conjure.client.goldfish.socket))

(config.merge
  {:client
   {:goldfish
    {:socket
     {:pipename nil
      :host_port nil
      :enable_completions true}}}})

(local cfg (config.get-in-fn [:client :goldfish :socket]))
(local state (client.new-state #(do {:repl nil})))

(set M.buf-suffix ".scm")
(set M.comment-prefix "; ")

(fn with-repl-or-warn [f _opts]
  (let [repl (state :repl)]
    (if (and repl (= :connected repl.status))
      (f repl)
      (log.append [(.. M.comment-prefix "No REPL running")]))))

(fn format-message [msg]
  (if msg.out
      (text.split-lines msg.out)
      msg.err
      (-> msg.err
          (text.prefixed-lines M.comment-prefix))
      [(.. M.comment-prefix "Empty result")]))

(fn display-result [msg]
  (log.append
    (->> (format-message msg)
         (a.filter #(not= "" $1)))))

(fn clean-input-code [code]
  (let [clean (str.trim code)]
    (when (not (str.blank? clean))
      clean)))

(fn completions-enabled? [] 
  (cfg [:enable_completions]))

(fn parse-goldfish-result [s]
  {:done? true
   :error? false
   :result s})

(fn M.eval-str [opts]
  (with-repl-or-warn
    (fn [repl]
      (-?> (clean-input-code opts.code)
           (repl.send
             (fn [msgs]
               (when (and (= 1 (a.count msgs))
                          (= "" (a.get-in msgs [1 :out])))
                 (a.assoc-in msgs [1 :out] (.. M.comment-prefix "Empty result")))
               (when opts.on-result
                 (opts.on-result (str.join "\n" (format-message (a.last msgs)))))
               (when (not opts.passive?)
                 (a.run! display-result msgs)))
             {:batch? true})))))

(fn M.eval-file [opts]
  (M.eval-str (a.assoc opts :code (.. "(load \"" opts.file-path "\")"))))

(fn M.doc-str [opts]
  (M.eval-str (a.update opts :code #(.. "(documentation " $1 ")"))))

(fn M.disconnect []
  (let [repl (state :repl)]
    (when repl
      (repl.destroy)
      (a.assoc repl :status :disconnected)
      (a.assoc (state) :repl nil))))

(fn M.connect [_opts]
  (M.disconnect)
  (let [pipename (cfg [:pipename])
        cfg-host-port (cfg [:host_port])
        host-port cfg-host-port]
    (a.assoc
      (state) :repl
      (socket.start
        {:parse-output parse-goldfish-result
         :pipename pipename
         :host-port host-port
         :on-success (fn [] (log.append [(.. M.comment-prefix "Connected")]))
         :on-error (fn [msg repl]
                     (display-result msg)
                     (repl.send ",q\n" (fn [])))
         :on-failure M.disconnect
         :on-close M.disconnect
         :on-stray-output display-result}))))

M
