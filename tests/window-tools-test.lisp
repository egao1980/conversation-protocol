(in-package #:conversation-protocol/tests)

;;; 0.5.1 (llm-protocol#36): window trimming never leaves a tool result
;;; without its call.

(defun %tool-history ()
  "sys, u1, assistant(tool call c1), tool(c1), assistant, u2, a2."
  (list (llm-protocol:system-turn "sys")
        (llm-protocol:user-turn "u1")
        (llm-protocol:make-llm-turn
         :role :assistant
         :parts (list (llm-protocol:make-llm-tool-call-part :id "c1" :name "f")))
        (llm-protocol:make-llm-turn
         :role :tool
         :parts (list (llm-protocol:make-llm-tool-result-part :id "c1" :content "r")))
        (llm-protocol:assistant-turn "a")
        (llm-protocol:user-turn "u2")
        (llm-protocol:assistant-turn "a2")))

(defun %first-non-system-role (turns)
  (llm-protocol:llm-turn-role
   (find :system turns :key #'llm-protocol:llm-turn-role :test-not #'eq)))

(deftest window-turns-keeps-tool-call-with-result
  (let ((kept (conversation-protocol:window-turns (%tool-history) 4)))
    (ok (eq :assistant (%first-non-system-role kept)))
    (ok (equal '(:system :assistant :tool :assistant :user :assistant)
               (mapcar #'llm-protocol:llm-turn-role kept)))))

(deftest window-memory-stores-no-leading-tool-turn
  (let ((mem (conversation-protocol:make-window-memory :window-size 2)))
    (conversation-protocol:remember mem (subseq (%tool-history) 0 5))
    (let ((stored (conversation-protocol:load-session
                   (conversation-protocol:memory-store mem)
                   (conversation-protocol:memory-session mem))))
      (ok (not (eq :tool (%first-non-system-role stored)))))))

(deftest token-window-memory-stores-no-leading-tool-turn
  (let ((mem (conversation-protocol:make-token-window-memory :max-tokens 6)))
    (conversation-protocol:remember mem (%tool-history))
    (let ((stored (conversation-protocol:load-session
                   (conversation-protocol:memory-store mem)
                   (conversation-protocol:memory-session mem))))
      (ok (not (eq :tool (%first-non-system-role stored))))
      (ok (find "u2" stored :key #'llm-protocol:turn-text :test #'equal)))))

(deftest token-window-keeps-last-user-turn-over-budget
  (let ((mem (conversation-protocol:make-token-window-memory :max-tokens 50)))
    (conversation-protocol:remember
     mem (list (llm-protocol:system-turn (make-string 400 :initial-element #\x))
               (llm-protocol:user-turn "the question")))
    (ok (equal '(:system :user)
               (mapcar #'llm-protocol:llm-turn-role
                       (conversation-protocol:load-session
                        (conversation-protocol:memory-store mem)
                        (conversation-protocol:memory-session mem)))))))
