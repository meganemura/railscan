module HelperFixture
  def heading = "Library"
  def page_size = 25
  def active = true
  def label
    if @signed_in
      "Member"
    else
      nil
    end
  end
end
