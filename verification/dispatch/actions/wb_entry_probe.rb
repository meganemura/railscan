AccessRow=Struct.new(:editor?)
Actor=Struct.new(:administrator?)
def editable(access,user)
  access&.editor? || user&.administrator?
end
raise unless editable(nil,nil).nil?
raise unless editable(AccessRow.new(false),nil).nil?
raise unless editable(AccessRow.new(true),nil)==true
raise unless editable(nil,Actor.new(false))==false
raise unless editable(nil,Actor.new(:other))==:other
# The branch guard uses the supplied argument, but the nested call defaults again.
class Entry
  attr_accessor :current
  def helper(user: current)
    user.books
  end
  def outer(user: current)
    user ? helper : :published
  end
end
entry=Entry.new
book_user=Struct.new(:books)
entry.current=book_user.new(:default)
raise unless entry.outer(user:book_user.new(:explicit))==:default
