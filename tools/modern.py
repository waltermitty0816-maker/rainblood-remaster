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
    cfg=dict(rgssVersion=1,defScreenW=640,defScreenH=480,windowTitle='雨血之死镇 · v0.1',execName='Game',
             fixedAspectRatio=True,winResizable=True,smoothScaling=2,enableSettings=False,enableReset=False,
             fontSub=['楷体>KaiTi','黑体>SimHei','宋体>SimHei'],fontKerning=False,
             dataPathOrg='RainbloodLocal',dataPathApp='Preview01',useScriptNames=True,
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
        if i==92:s=s.replace('mes_name.size / 2 * FUKI::NAME_FONT_SIZE','mes_name.length * FUKI::NAME_FONT_SIZE')
        if i==102:
            s=s[:s.index('module Screen')]+'''module Screen
  def self.shot(*args)
    path = "Save/shot.png"
    File.delete(path) if File.file?(path)
    Graphics.screenshot(path)
  rescue StandardError
    RB.toast("预览图保存失败")
  end
end

'''+s[s.index('class Window_File'):]
            s=s.replace('if FileTest.exist?(BBS_66RPG_DIR+"Yuxue1_#{@index}.jpg")','''preview = BBS_66RPG_DIR + "Yuxue1_#{@index}"
      preview += File.file?(preview+".png") ? ".png" : ".jpg"
      if File.file?(preview)''').replace('Bitmap.new(BBS_66RPG_DIR+"Yuxue1_#{@index}.jpg")','Bitmap.new(preview)')
            s=s.replace('shot.jpg','shot.png').replace('#{@command_window.index}.jpg','#{@command_window.index}.png').replace('rxdata", "r"','rxdata", "rb"')
            s=s.replace('Loading Failed','暂无预览')
        if i==105:s=s.replace('(["楷体","黑体","宋体"])','RB.font')
        s=s.replace('(["楷体","黑体","宋体"])','RB.font')
        items[i][1]=('S%03d'%i).encode()
        items[i][2]=zlib.compress(s.encode())

