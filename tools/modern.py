"""mkxp-z port of the Rainblood baseline. Rewrites only the in-memory archive."""
import shutil,hashlib,zlib,json,os
from pathlib import Path
from export_scripts import decode
ROOT=Path(__file__).resolve().parents[1]
PIN='6bfa3713e7499c0be05b7375d9296fe2bdcf8a91e10a25a2a2787cd57aff1ebb'
def install(engine,dest,test):
    exe=engine/'mkxp-z.x86_64.exe'
    if hashlib.sha256(exe.read_bytes()).hexdigest()!=PIN:raise ValueError('Unexpected engine build')
    shutil.copy2(exe,dest/'Game.exe')
    shutil.copy2(engine/'LICENSE.txt',dest/'mkxp-z-LICENSE.txt')
    (dest/'Game.ini').write_text('[Game]\nLibrary=RGSS102J.dll\nScripts=Data\\Scripts.rxdata\nTitle=Rainblood\nRTP1=\nRTP2=\nRTP3=\n',encoding='ascii')
    fonts=dest/'Fonts'
    fonts.mkdir(exist_ok=True)
    # 仅打包开源标准比例版霞鹜文楷 (LXGW WenKai, SIL OFL-1.1) 及其许可与来源清单
    wk_src = ROOT/'vendor'/'fonts'/'lxgw-wenkai'
    for fname in ['LXGWWenKai-Regular.ttf', 'LXGWWenKai-Medium.ttf', 'OFL.txt', 'SOURCE.txt']:
        fp = wk_src / fname
        if fp.is_file():
            shutil.copy2(fp, fonts / fname)
    # 清理旧预览遗留的混杂字体副本
    for old_font in ['simkai.ttf','simhei.ttf','STXINGKA.TTF','STSONG.TTF','STFANGSO.TTF']:
        op = fonts / old_font
        if op.is_file():
            op.unlink()
    cfg=dict(rgssVersion=1,defScreenW=640,defScreenH=480,windowTitle='雨血之死镇 · v0.4.2',execName='Game',
             enableHires=True,textureScalingFactor=2.0,framebufferScalingFactor=2.0,atlasScalingFactor=1.0,
             fixedAspectRatio=True,winResizable=True,smoothScaling=1,fontHinting=1,smoothScalingDown=1,enableSettings=False,enableReset=False,
             fontSub=[
                 '楷体>LXGW WenKai','黑体>LXGW WenKai','宋体>LXGW WenKai',
                 '华文行楷>LXGW WenKai Medium','华文宋体>LXGW WenKai','华文仿宋>LXGW WenKai',
                 'KaiTi>LXGW WenKai','SimHei>LXGW WenKai','SimSun>LXGW WenKai',
                 'STXingkai>LXGW WenKai Medium','STSong>LXGW WenKai','STFangsong>LXGW WenKai'
             ],fontKerning=False,
             dataPathOrg='RainbloodLocal',dataPathApp='Preview042',useScriptNames=True,
             pathCache=False,showCursor=True,vsync=True)
    (dest/'mkxp.json').write_text(json.dumps(cfg,ensure_ascii=False,indent=2),encoding='utf-8')
    (dest/'mkxp-source.txt').write_text('https://github.com/mkxp-z/mkxp-z/tree/a8f9d9ee331034b7778d0f6c3a5603de8b87388f\nBundled font: LXGW WenKai (SIL OFL-1.1) in Fonts/ (see Fonts/OFL.txt & Fonts/SOURCE.txt).\n',encoding='ascii')
    if not (dest/'Rainblood.ini').exists():shutil.copy2(ROOT/'src/Rainblood.ini',dest/'Rainblood.ini')

def adapt(items):
    for i,(_,name,raw) in enumerate(items):
        s=decode(zlib.decompress(raw))[0].replace('\r','')
        if i==0:s=(ROOT/'src/runtime.rb').read_text(encoding='utf-8')
        if i==1:s='' # mkxp reset disabled, pause handled by enhancements
        if i==31:
            # Release all battle viewports (including enemy viewports @viewport2_1..5)
            old_vp = "    @viewport1.dispose\n    @viewport2.dispose\n    @viewport3.dispose\n    @viewport4.dispose"
            assert old_vp in s, "Spriteset_Battle dispose pattern missing"
            s = s.replace(old_vp, "    [@viewport1, @viewport2, @viewport2_1, @viewport2_2, @viewport2_3, @viewport2_4, @viewport2_5, @viewport3, @viewport4].each { |vp| vp.dispose if vp && !vp.disposed? }")
        if i==59:s=s.replace('_Head.png','_head.png')
        if i==73:s=s.replace('for i in 0..12','for i in 0..11')
        if i==92:
            # Consume markup without handing synthetic control codes to the font,
            # and properly release portrait/name bitmaps on close and dispose.
            old_name_disp = "    if @name_win != nil\n      @name_win.dispose\n      @name_win = nil\n      @name_contents.dispose\n      @name_contents = nil\n    end"
            assert old_name_disp in s, "Window_FukiMessage del_fukidasi pattern missing"
            s = s.replace(old_name_disp, """    if @name_win != nil
      @name_win.dispose unless @name_win.disposed?
      @name_win = nil
    end
    if @name_contents != nil
      @name_contents.bitmap.dispose if @name_contents.bitmap && !@name_contents.bitmap.disposed?
      @name_contents.dispose unless @name_contents.disposed?
      @name_contents = nil
    end""")
            s=s.replace("def dispose\n    terminate_message","""def dispose
    if @tale != nil
      @tale.dispose unless @tale.disposed?
      @tale = nil
    end
    if @name_win != nil
      @name_win.dispose unless @name_win.disposed?
      @name_win = nil
    end
    if @name_contents != nil
      @name_contents.bitmap.dispose if @name_contents.bitmap && !@name_contents.bitmap.disposed?
      @name_contents.dispose unless @name_contents.disposed?
      @name_contents = nil
    end
    terminate_message""")
            s=s.replace('MES_FONT_SIZE = 18', 'MES_FONT_SIZE = 20').replace('FUKI_OPACITY = 150','FUKI_OPACITY = 212').replace('MES_OPACITY = 150','MES_OPACITY = 206')
            s=s.replace('h = @h * (self.contents.font.size + 10) + 26','h = @h * (self.contents.font.size + 10) + 30')
            s=s.replace('self.contents.draw_text(4+@dx, (font_size+10)*@dy, font_size, font_size, c)',r'''return if c.ord < 32
        self.contents.draw_text(4+@dx, (font_size+10)*@dy, font_size+5, font_size+4, c)''')
            s=s.replace('self.height = 160','self.height = [160, [@h.to_i*30+32, 448].min].max')
            s=s.replace('self.y = 304','self.y = 464-self.height').replace('self.y = 160','self.y = (480-self.height)/2')
            s=s.replace('mes_name.size / 2 * FUKI::NAME_FONT_SIZE','mes_name.length * FUKI::NAME_FONT_SIZE')
        if i==94:
            # Release leaked @viewport4 and fix original @panarama typos in Spriteset_Map
            old_map_vp = "    @viewport1.dispose\n    @viewport2.dispose\n    @viewport3.dispose"
            assert old_map_vp in s, "Spriteset_Map dispose pattern missing"
            s = s.replace(old_map_vp, "    [@viewport1, @viewport2, @viewport3, @viewport4].each { |vp| vp.dispose if vp && !vp.disposed? }")
            old_pano = "      if @panorama.bitmap != nil\n        @panorama.bitmap.dispose\n        @panarama2.bitmap.dispose\n        @panarama3.bitmap.dispose\n        @panorama2.bitmap = nil\n        @panarama.bitmap = nil\n        @panorama3.bitmap = nil\n      end"
            assert old_pano in s, "Spriteset_Map panorama typo pattern missing"
            s = s.replace(old_pano, """      [@panorama, @panorama2, @panorama3].each do |pl|
        if pl && pl.bitmap
          pl.bitmap.dispose unless pl.bitmap.disposed?
          pl.bitmap = nil
        end
      end""")
        if i==102:
            s=s[:s.index('module Screen')]+'''module Screen
  def self.shot(*args)
    path = "Save/shot.png"
    File.delete(path) if File.file?(path)
    snap = Graphics.snap_to_bitmap
    (snap.hires || snap).to_file(path)
  rescue StandardError
    RB.toast("预览图保存失败")
  ensure
    snap.dispose if snap && !snap.disposed?
  end
end

'''+s[s.index('class Window_File'):]
            old_wf_clear = "    self.contents.clear\n    for i in @sp_ch\n      i.visible = false\n    end\n    @sprite.visible = false"
            assert old_wf_clear in s, "Window_File refresh pattern missing"
            s = s.replace(old_wf_clear, """    self.contents.clear
    @sp_ch.each { |sp| sp.dispose if sp && !sp.disposed? }
    @sp_ch.clear
    if @sprite.bitmap && !@sprite.bitmap.disposed?
      @sprite.bitmap.dispose
      @sprite.bitmap = nil
    end
    @sprite.visible = false""")
            old_wf_disp = "  def dispose\n    super\n    @sprite.dispose\n    @backsp.dispose\n    for i in @sp_ch\n      i.dispose\n    end\n  end"
            assert old_wf_disp in s, "Window_File dispose pattern missing"
            s = s.replace(old_wf_disp, """  def dispose
    super
    if @sprite && !@sprite.disposed?
      @sprite.bitmap.dispose if @sprite.bitmap && !@sprite.bitmap.disposed?
      @sprite.dispose
    end
    @backsp.dispose if @backsp && !@backsp.disposed?
    @sp_ch.each { |sp| sp.dispose if sp && !sp.disposed? }
    @sp_ch.clear
  end""")
            old_menu_shot = "class Scene_Menu\n  alias bbs_66rpg_shotsave_main main\n  def main\n    if @menu_index == 0\n      Screen::shot\n    end   \n    bbs_66rpg_shotsave_main\n  end\nend"
            assert old_menu_shot in s, "Scene_Menu shot pattern missing"
            s = s.replace(old_menu_shot, """class Scene_Map
  alias bbs_66rpg_shotsave_call_menu call_menu
  def call_menu
    Screen::shot
    bbs_66rpg_shotsave_call_menu
  end
end""")
            s=s.replace('if FileTest.exist?(BBS_66RPG_DIR+"Yuxue1_#{@index}.jpg")','''preview = BBS_66RPG_DIR + "Yuxue1_#{@index}"
      preview += File.file?(preview+".png") ? ".png" : ".jpg"
      if File.file?(preview)''').replace('Bitmap.new(BBS_66RPG_DIR+"Yuxue1_#{@index}.jpg")','Bitmap.new(preview)')
            s=s.replace('shot.jpg','shot.png').replace('#{@command_window.index}.jpg','#{@command_window.index}.png').replace('rxdata", "r"','rxdata", "rb"')
            s=s.replace('@sprite.zoom_x = 0.7','@sprite.zoom_x = 448.0 / @sprite.bitmap.width if @sprite.bitmap').replace('@sprite.zoom_y = 0.7','@sprite.zoom_y = 336.0 / @sprite.bitmap.height if @sprite.bitmap')
            s=s.replace('Loading Failed','暂无预览')
        if i==105:s=s.replace('(["楷体","黑体","宋体"])','RB.font')
        s=s.replace('(["楷体","黑体","宋体"])','RB.font')
        items[i][1]=('S%03d'%i).encode()
        items[i][2]=zlib.compress(s.encode())

