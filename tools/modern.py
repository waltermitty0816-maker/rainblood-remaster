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
    for font in ['simkai.ttf','simhei.ttf']:
        shutil.copy2(Path(os.environ['WINDIR'])/'Fonts'/font,fonts/font)
    cfg=dict(rgssVersion=1,defScreenW=640,defScreenH=480,windowTitle='雨血之死镇 · v0.2',execName='Game',
             enableHires=True,textureScalingFactor=2.0,framebufferScalingFactor=2.0,atlasScalingFactor=2.0,
             fixedAspectRatio=True,winResizable=True,smoothScaling=3,fontHinting=0,smoothScalingDown=2,enableSettings=False,enableReset=False,
             fontSub=['楷体>KaiTi','黑体>SimHei','宋体>SimHei'],fontKerning=False,
             dataPathOrg='RainbloodLocal',dataPathApp='Preview02',useScriptNames=True,
             pathCache=False,showCursor=True,vsync=False)
    (dest/'mkxp.json').write_text(json.dumps(cfg,ensure_ascii=False,indent=2),encoding='utf-8')
    (dest/'mkxp-source.txt').write_text('https://github.com/mkxp-z/mkxp-z/tree/a8f9d9ee331034b7778d0f6c3a5603de8b87388f\nLocal Windows fonts in Fonts/ are specific to this installation.\n',encoding='ascii')
    if not (dest/'Rainblood.ini').exists():shutil.copy2(ROOT/'src/Rainblood.ini',dest/'Rainblood.ini')

def adapt(items):
    for i,(_,name,raw) in enumerate(items):
        s=decode(zlib.decompress(raw))[0].replace('\r','')
        if i==0:s=(ROOT/'src/runtime.rb').read_text(encoding='utf-8')
        if i==1:s='' # mkxp reset disabled, pause handled by enhancements
        if i==59:s=s.replace('_Head.png','_head.png')
        if i==73:s=s.replace('for i in 0..12','for i in 0..11')
        if i==92:
            # Consume markup without handing synthetic control codes to the font.
            s=s.replace("def dispose\n    terminate_message","def dispose\n    del_fukidasi if @name_win or @tale\n    terminate_message")
            s=s.replace('MES_FONT_SIZE = 18', 'MES_FONT_SIZE = 20').replace('FUKI_OPACITY = 150','FUKI_OPACITY = 212').replace('MES_OPACITY = 150','MES_OPACITY = 206')
            s=s.replace('h = @h * (self.contents.font.size + 10) + 26','h = @h * (self.contents.font.size + 10) + 30')
            s=s.replace('self.contents.draw_text(4+@dx, (font_size+10)*@dy, font_size, font_size, c)',r'''return if c.ord < 32
        self.contents.draw_text(4+@dx, (font_size+10)*@dy, font_size+5, font_size+4, c)''')
            s=s.replace('self.height = 160','self.height = [160, [@h.to_i*30+32, 448].min].max')
            s=s.replace('self.y = 304','self.y = 464-self.height').replace('self.y = 160','self.y = (480-self.height)/2')
            s=s.replace('mes_name.size / 2 * FUKI::NAME_FONT_SIZE','mes_name.length * FUKI::NAME_FONT_SIZE')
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

