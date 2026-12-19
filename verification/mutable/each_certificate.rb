# frozen_string_literal: true

require "open3"
require "tmpdir"

# Reify a supplied finite graph and a separately computed bound.
# The certificate never asserts the completeness of the graph itself.
module EachCertificate
  def self.disjoin(rows)
    rows.empty? ? "False" : rows.join(" ∨ ")
  end

  def self.emit(inputs, graph, result, selection = nil)
    raise ArgumentError if inputs.empty? || result[:unknown]
    tags = {}
    encode = lambda { |value| tags[value] ||= tags.size }
    arrays = inputs.map { |input| "a = #{input.map(&encode).inspect}" }
    edges = []
    accepted = []
    stops = []
    graph.each_with_index do |steps, pc|
      steps.each do |item|
        step = selection ? item.step : item
        stops << "p = #{pc}" if step.control == :break
        move = case step.control
               when :break, :escape then next
               when :next, :normal then "advance"
               when :redo then "redo"
               else raise ArgumentError
               end
        op = case step.write
             in [:keep] | [:shift] | [:clear] then ".#{step.write.first}"
             in [:overwrite | :replace | :append, value] then ".#{step.write.first} #{encode.call(value)}"
             else raise ArgumentError
             end
        raise ArgumentError unless step.target.is_a?(Integer) && step.target >= 0
        accepted << "(p = #{pc} ∧ op = #{op})" if selection && move == "advance" && item.truthy
        edges << "(p = #{pc} ∧ op = #{op} ∧ m = .#{move} ∧ q = #{step.target})"
      end
    end
    tables = %i[held stock].map do |key|
      rows = result.fetch(key).map do |pc, set|
        raise ArgumentError unless pc.is_a?(Integer) && pc >= 0
        "(p = #{pc} ∧ x ∈ #{set.map(&encode).inspect})"
      end
      "def #{key} (p x : Nat) := #{disjoin(rows)}"
    end
    base = <<~LEAN
      open Sigfactory.EachSuffix
      def inputs (a : List Nat) := #{disjoin(arrays)}
      def edge (p : Nat) (op : Change Nat) (m : Move) (q : Nat) := #{disjoin(edges)}
      #{tables.join("\n")}
      theorem reported : ∀ p x, held p x → x ∈ (#{result.fetch(:values).map(&encode).inspect} : List Nat) := by
        simp [held] <;> grind
      theorem checked : Closed edge inputs held stock := by
        constructor
        · simp [inputs, held, stock] <;> grind
        · intro p op; cases op <;> simp [edge, bound, held, stock] <;> grind
        · intro p op; cases op <;> simp [edge, bound, held, stock] <;> grind
    LEAN
    return base unless selection
    cells = selection.fetch(:slots).map do |pc, set|
      raise ArgumentError unless pc.is_a?(Integer) && pc >= 0
      zs = set.map { |v| v.equal?(SelectBound::ABSENT) ? "none" : "some #{encode.call(v)}" }
      "(p = #{pc} ∧ z ∈ [#{zs.join(", ")}])"
    end
    base + <<~LEAN
      def cells (p : Nat) (z : Option Nat) := #{disjoin(cells)}
      def accept (p : Nat) (op : Change Nat) := #{disjoin(accepted)}
      def stops (p : Nat) := #{disjoin(stops)}
      theorem positions : SlotClosed edge inputs stock cells := by
        constructor
        · simp [inputs, cells] <;> grind
        · intro p op; cases op <;> simp [edge, slot, cells, stock] <;> grind
        · intro p op; cases op <;> simp [edge, bound, cells, stock] <;> grind
      theorem output : ∀ p op z, accept p op → (∃ t, cells p t) →
          slot (cells p) (stock p) op z →
          z.getD #{encode.call(nil)} ∈ (#{selection.fetch(:selected).map(&encode).inspect} : List Nat) := by
        intro p op z
        cases op <;> cases z <;> simp [accept, cells, slot, stock, Option.getD] <;> grind
      theorem breaks : ∀ p t, cells p t → stops p → #{selection.fetch(:may_break) == true ? "True" : "False"} := by
        simp [cells, stops] <;> grind
    LEAN
  end

  def self.check(inputs, graph, result, selection = nil)
    Dir.mktmpdir do |dir|
      file = File.join(dir, "Check.lean")
      File.write(file, File.read(File.join(__dir__, "EachSuffix.lean")) + "\n" + emit(inputs, graph, result, selection))
      Open3.capture2e("lean", file)
    end
  end
end
