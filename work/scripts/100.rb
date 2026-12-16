module RPG
 class Sprite < ::Sprite
   def damage(value, critical)
     dispose_damage
     if value.is_a?(Numeric)
       damage_string = value.abs.to_s
     else
       damage_string = value.to_s
     end
     bitmap = Bitmap.new(160, 48)
     bitmap.font.name = (["楷体","黑体","宋体"])
     bitmap.font.size = 32
     bitmap.font.color.set(0, 0, 0)
     bitmap.draw_text(-1, 12-1, 160, 36, damage_string, 1)
     bitmap.draw_text(+1, 12-1, 160, 36, damage_string, 1)
     bitmap.draw_text(-1, 12+1, 160, 36, damage_string, 1)
     bitmap.draw_text(+1, 12+1, 160, 36, damage_string, 1)
     if value.is_a?(Numeric) and value < 0
       bitmap.font.color.set(176, 255, 144)
     else
       bitmap.font.color.set(255, 255, 255)
     end
     bitmap.draw_text(0, 12, 160, 36, damage_string, 1)
     if critical
       bitmap.font.name = (["楷体","黑体","宋体"])
       bitmap.font.size = 30
       bitmap.font.color.set(0, 0, 0)
       bitmap.draw_text(-1, -1, 160, 30, "会心一击！", 1)
       bitmap.draw_text(+1, -1, 160, 30, "会心一击！", 1)
       bitmap.draw_text(-1, +1, 160, 30, "会心一击！", 1)
       bitmap.draw_text(+1, +1, 160, 30, "会心一击！", 1)
       bitmap.font.color.set(255, 100, 100)
       bitmap.draw_text(0, 0, 160, 30, "会心一击！", 1)
     end
     @_damage_sprite = ::Sprite.new(self.viewport)
     @_damage_sprite.bitmap = bitmap
     @_damage_sprite.ox = 80
     @_damage_sprite.oy = 20
     @_damage_sprite.x = self.x
     @_damage_sprite.x -= self.bitmap.width/2-60 if @battler.is_a?(Game_Actor)
     @_damage_sprite.x -= self.bitmap.width/2-100 if @battler.is_a?(Game_Enemy)
     @_damage_sprite.y = self.y - self.oy / 2-50
     @_damage_sprite.y = self.y - self.oy / 2 if @battler.is_a?(Game_Actor)
     @_damage_sprite.z = 5000
     @_damage_duration = 40
   end
 end
end