# Loads only copies of the known baseline slots and verifies their first map render.
class Scene_Intro
  alias rb_legacy_intro main
  def main
    rb_legacy_intro
    raise unless File.read(".rainblood-build").start_with?("('legacy',")
    File.open("Playtest.log","w") do |log|
      2.times do |i|
        path="Save/Yuxue1_#{i}.rxdata"
        raise 'format' unless RB::Saves.valid?(path)
        preview=Window_File.new(i)
        preview.dispose
        raise 'restore' unless RB::Saves.restore(path)
        sprites=Spriteset_Map.new
        sprites.update
        Graphics.transition(1)
        Graphics.update
        sprites.dispose
        Graphics.freeze
        log.puts "PASS slot #{i+1} header, preview, restore and map rendering"
      end
    end
    File.write("Done.txt","PASS 2 old saves")
    exit
  end
end
