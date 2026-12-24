(defsystem "conversation-protocol"
  :version "0.5.1"
  :description "CLOS conversation memory protocol for cl-stack (session store + buffer/window/token-window)"
  :author "Nikolai Matiushev"
  :license "MIT"
  :depends-on ((:version "llm-protocol" "0.13.0"))
  :properties (:cl-repo
               (:ci (:with ("conversation-protocol/summary"))))
  :serial t
  :pathname "src"
  :components ((:file "package")
               (:file "conditions")
               (:file "protocol")
               (:file "memory"))
  :in-order-to ((test-op (test-op "conversation-protocol/tests"))))

(defsystem "conversation-protocol/summary"
  :version "0.5.0"
  :description "LLM summary-memory for conversation-protocol (generate isolated from core)"
  :author "Nikolai Matiushev"
  :license "MIT"
  :depends-on ("conversation-protocol" (:version "llm-protocol" "0.5.0"))
  :serial t
  :pathname "src/summary"
  :components ((:file "memory")
               (:file "provider"))
  :in-order-to ((test-op (test-op "conversation-protocol/tests"))))

(defsystem "conversation-protocol/tests"
  :depends-on ("conversation-protocol" "conversation-protocol/summary" (:version "rove" "0.15.1") (:version "rove-fixtures" "0.1.2"))
  :pathname "tests"
  :serial t
  :components ((:file "package")
               (:file "protocol-test")
               (:file "memory-test")
               (:file "restarts-test")
               (:file "provider-test")
               (:file "instructions-test")
               (:file "window-tools-test"))
  :perform (test-op (o c)
             (unless (symbol-call :rove :run c)
               (error "tests failed for ~A" (component-name c)))))
