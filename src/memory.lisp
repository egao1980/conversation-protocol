(in-package #:conversation-protocol)

;;; In-tree store + buffer / window / token-window.
;;; LLM summary-memory lives in conversation-protocol/summary (uses generate).
;;; SQL persist is conversation-backend-sql.

(defclass in-memory-conversation-store (conversation-store)
  ((sessions :initform (make-hash-table :test 'equal)
             :accessor in-memory-store-sessions)))

(defun make-in-memory-conversation-store ()
  (make-instance 'in-memory-conversation-store))

(defmethod load-session ((store in-memory-conversation-store) session)
  (copy-list (gethash (coerce-session session) (in-memory-store-sessions store))))

(defmethod save-session ((store in-memory-conversation-store) session turns)
  (setf (gethash (coerce-session session) (in-memory-store-sessions store))
        (copy-list (llm-protocol:coerce-turns turns)))
  store)

(defmethod delete-session ((store in-memory-conversation-store) session)
  (let* ((sid (coerce-session session))
         (table (in-memory-store-sessions store)))
    (if (nth-value 1 (gethash sid table))
        (remhash sid table)
        (restart-case
            (error 'conversation-session-not-found
                   :session sid
                   :message (format nil "unknown session ~s" sid))
          (continue ()
            :report "Skip missing session"
            nil)
          (use-value (value)
            :report "Return a supplied value"
            (return-from delete-session value))))
    store))

(defmethod initialize-instance :after ((memory conversation-memory) &key)
  (unless (memory-store memory)
    (setf (memory-store memory) (make-in-memory-conversation-store)))
  (setf (memory-session memory) (coerce-session (memory-session memory))))

(defclass buffer-memory (conversation-memory) ())

(defclass window-memory (conversation-memory)
  ((window-size :initarg :window-size :accessor window-memory-size :initform 10)))

(defun %default-store (store)
  (or store (make-in-memory-conversation-store)))

(defun make-buffer-memory (&key store (session "default"))
  (make-instance 'buffer-memory
                 :store (%default-store store)
                 :session (coerce-session session)))

(defun make-window-memory (&key store (session "default") (window-size 10))
  (check-type window-size (integer 0 *))
  (make-instance 'window-memory
                 :store (%default-store store)
                 :session (coerce-session session)
                 :window-size window-size))

(defmethod apply-memory-policy ((memory window-memory) turns)
  (window-turns turns (window-memory-size memory)))

(defun use-buffer-memory (&rest args &key &allow-other-keys)
  (setf *conversation-memory* (apply #'make-buffer-memory args)))

(defun use-window-memory (&rest args &key &allow-other-keys)
  (setf *conversation-memory* (apply #'make-window-memory args)))

(defclass token-window-memory (conversation-memory)
  ((max-tokens :initarg :max-tokens :accessor token-window-memory-max-tokens
               :initform nil)
   (backend :initarg :backend :accessor token-window-memory-backend :initform nil)
   (reserve :initarg :reserve :accessor token-window-memory-reserve :initform 0)
   (model :initarg :model :accessor token-window-memory-model :initform nil))
  (:documentation "Window by COUNT-TOKENS / FIT-TURNS, not turn count.
   MAX-TOKENS is the FIT-TURNS budget. BACKEND is optional (heuristic
   COUNT-TOKENS ignores it). System turns are kept."))

(defun %token-count-backend (memory)
  "BACKEND for COUNT-TOKENS / FIT-TURNS. NIL → *LLM-BACKEND* or a dummy
   LLM-BACKEND so the null method does not demand a live generator."
  (or (token-window-memory-backend memory)
      llm-protocol:*llm-backend*
      (make-instance 'llm-protocol:llm-backend)))

(defun make-token-window-memory (&key store (session "default")
                                    max-tokens backend (reserve 0) model)
  (check-type max-tokens (or null (integer 0 *)))
  (check-type reserve (integer 0 *))
  (make-instance 'token-window-memory
                 :store (%default-store store)
                 :session (coerce-session session)
                 :max-tokens max-tokens
                 :backend backend
                 :reserve reserve
                 :model model))

(defun %count-tokens (backend thing)
  (llm-protocol:count-tokens backend thing))

(defun %fit-turns (turns backend &key max-tokens reserve)
  "LLM-PROTOCOL:FIT-TURNS (0.13.0: drops a tool call with its results, keeps
the newest user turn). NIL MAX-TOKENS: the model's context window."
  (llm-protocol:fit-turns
   turns backend
   :policy (llm-protocol:make-token-fit-policy :max-tokens max-tokens
                                               :reserve (or reserve 0))))

(defmethod apply-memory-policy ((memory token-window-memory) turns)
  (%fit-turns turns (%token-count-backend memory)
              :max-tokens (token-window-memory-max-tokens memory)
              :reserve (token-window-memory-reserve memory)))

(defun use-token-window-memory (&rest args &key &allow-other-keys)
  (setf *conversation-memory* (apply #'make-token-window-memory args)))
