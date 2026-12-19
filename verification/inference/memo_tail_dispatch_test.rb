# frozen_string_literal: true
require_relative "memo_tail_dispatch"

def infer(sources,models,boot)
  rows = NormalTailGraph.index(sources)
  seeds,links = MemoTailDispatch.build(rows,models:,closed:rows.keys.map(&:first).uniq,boot:)
  [rows,seeds,NormalTailGraph.solve(rows,links)]
end
src = <<~CODE
  module Store
    def self.put(x) = true
  end
  class Account
    def update = Store.put(1)
  end
  class Service
    def self.default
      @record ||= Account.find_by!(name: "default")
    end
    def self.run = default.update
    def self.call(x) = run
  end
CODE
def counts(text,models=["Account"],boot="simulation")
  infer({"demo.rb"=>text},models,boot).map(&:size)
end
raise unless counts(src) == [5,1,4]
raise unless counts(src,[]) == [5,0,2]
raise unless counts(src,["Account"],nil) == [5,0,1]
raise unless counts(src.sub("find_by!","find_by")) == [5,0,2]
raise unless counts(src.sub("def self.run","def self.reset; @record = 1; end; def self.run")) == [6,0,2]
raise unless counts(src.sub("true","unknown")) == [5,1,0]
if ARGV.first
  app = File.join(ARGV.first,"app/models")
  files = %w[keystore inactive_user user].to_h { |name| [name,File.read(File.join(app,"#{name}.rb"))] }
  rows,seeds,state = infer(files,["User"],"conditional")
  raise unless rows.size == 63 && state.size == 6 && seeds.size == 2
  seeds.each_key { |key| raise if state.key?(key) }
  p [rows.size,seeds.keys,state.keys]
end
