require_relative "macro_chain"

def parse(src)
  tree = Prism.parse(src)
  raise unless tree.success?
  tree.value.statements.body.first
end

fn = parse("def install(x, association:, filter:); end")
env = MacroChain.bind(fn,parse("install :container, filter: :published, association: :entries"))
raise unless env=={x:"container",association:"entries",filter:"published"}
raise if MacroChain.bind(fn,parse("install :container, **opts"))
raise if MacroChain.bind(fn,parse("install key, association: :entries, filter: :published"))
contracts = {}
def add(contracts,owner,name,returns)
  contracts[[owner,"instance",name]] = {types:returns,sources:["sha"]}
end
add(contracts,"Entry::_Record","container",["::Container"])
add(contracts,"Entry::_Unsaved","container",["::Container?"])
steps = [["container",0]]
raise unless MacroChain.reduce(steps,{},contracts,"::Entry").first=="::Container?"
contracts.delete(["Entry::_Unsaved","instance","container"])
raise if MacroChain.reduce(steps,{},contracts,"::Entry")
add(contracts,"Entry::ActiveRecord_Relation","last",["::Entry?","::Array[::Entry]"])
types = {"siblings"=>"::Entry::ActiveRecord_Relation"}
raise unless MacroChain.reduce([["siblings",0],["last",0]],types,contracts,"::Entry").first=="::Entry?"
raise if MacroChain.reduce([["siblings",0],["last",1]],types,contracts,"::Entry")
raise if MacroChain.chain(parse("siblings&.last"),{})
