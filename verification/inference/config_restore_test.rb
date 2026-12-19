require_relative "config_restore"

def classify(args)
  n = Prism.parse("set(#{args})").value.statements.body.first
  ConfigRestore.input(n,1,"DEFAULT",:@before)
end
raise unless classify("")==:default
raise unless classify("x, nil")==:nil
raise unless classify("x, DEFAULT")==:constant
raise unless classify("*@before")==:restore
raise if classify("x, *@before")
raise if classify("*@other")
raise if classify("x, unknown")
edges = [[:config,:snapshot],[:snapshot,:arg],[:arg,:config]]
raise unless ConfigRestore.propagate({},edges).values.all?(&:empty?)
types = ConfigRestore.propagate({config:["nil"],arg:["String"]},edges)
raise unless types.values.all? { _1.sort==%w[String nil] }
