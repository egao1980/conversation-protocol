(in-package #:conversation-protocol/tests)

;;; 0.5.0 (egao1980/ai-agent-protocol#46): COMPACT-TURNS takes :INSTRUCTIONS
;;; for one call. The memory's own prompt and instructions stay as they were,
;;; so runs that share the memory never see another call's instructions.

(defun %long-talk ()
  (list (llm-protocol:system-turn "sys")
        (llm-protocol:user-turn "old question")
        (llm-protocol:assistant-turn "old answer")
        (llm-protocol:user-turn "q2")
        (llm-protocol:assistant-turn "done")))

(deftest summary-compaction-takes-per-call-instructions
  (let* ((box (list nil))
         (mem (conversation-protocol:make-summary-memory
               :backend (%capturing-sum-backend box) :tail-tokens 3))
         (prompt (conversation-protocol:summary-memory-prompt mem)))
    (multiple-value-bind (out did)
        (conversation-protocol:compact-turns mem (%long-talk) :instructions "Keep file names.")
      (declare (ignore out))
      (ok did)
      (let ((system (%text (first (car box)))))
        (ok (search "## Next Move" system) "the memory's prompt is still sent")
        (ok (search "Keep file names." system) "the call's instructions are added")))
    (ok (eq prompt (conversation-protocol:summary-memory-prompt mem))
        "the memory's prompt is unchanged")
    (conversation-protocol:compact-turns mem (%long-talk))
    (ng (search "Keep file names." (%text (first (car box))))
        "the next call does not see them")))

(deftest provider-compaction-takes-per-call-instructions
  (let* ((seen (list nil))
         (mem (conversation-protocol:make-provider-compaction-memory
               :instructions "keep names")))
    (conversation-protocol:compact-turns mem (%talk) :backend (%native "PSUM" seen)
                                                     :instructions "and paths")
    (let ((sent (second (car seen))))
      (ok (search "keep names" sent))
      (ok (search "and paths" sent)))
    (conversation-protocol:compact-turns mem (%talk) :backend (%native "PSUM" seen))
    (ok (equal "keep names" (second (car seen))) "the next call sends the memory's own")))

(defclass %old-style-memory (conversation-protocol:conversation-memory) ())

(defmethod conversation-protocol:compact-turns ((memory %old-style-memory) turns &key backend)
  (declare (ignore backend))
  (values turns :old-style))

(deftest a-method-without-instructions-still-works
  (ok (eq :old-style
          (nth-value 1 (conversation-protocol:compact-turns
                        (make-instance '%old-style-memory) (%talk)
                        :instructions "ignored")))
      "a method written for 0.4.0 (&key backend) accepts the call"))
