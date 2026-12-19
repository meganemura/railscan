# frozen_string_literal: true
require_relative "association_matrix"
src = <<~'CODE'
  module Naming
    def kind
      self.class.to_s.remove("Controller").demodulize.singularize
    end
    def label
      kind.underscore
    end
    def assign
      instance_variable_set "@#{label}", @item.target
    end
  end
CODE
raise unless AssociationMatrix.derive(src) == %w[Naming kind label assign target @item]
raise if AssociationMatrix.derive(src.sub("@item.target","@item.target || fallback"))
raise if AssociationMatrix.derive(src.sub("kind.underscore","unknown.underscore"))
raise if AssociationMatrix.derive(src.sub("instance_variable_set","other.instance_variable_set"))
matrix = AssociationMatrix.project({"A"=>%w[body],"B"=>%w[body extra]},{"A"=>%w[body],"B"=>%w[body extra]})
raise unless matrix.size == 4 && matrix.map { _1[:missing] } == [[],[],["extra"],[]]
