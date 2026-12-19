using System;
using System.IO;
using System.Text;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Windows.Forms;
using System.Runtime.InteropServices;
using System.Reflection;

[assembly: AssemblyTitle("雨血：死镇 · 启动器")]
[assembly: AssemblyVersion("0.4.2.0")]

internal static class Palette {
    internal static readonly Color Paper = Color.FromArgb(235, 230, 215);
    internal static readonly Color Muted = Color.FromArgb(173, 177, 174);
    internal static readonly Color Line  = Color.FromArgb(68, 73, 74);
    internal static readonly Color Ink   = Color.FromArgb(24, 29, 31);
    internal static readonly Color Panel = Color.FromArgb(34, 40, 43);
    internal static readonly Color Rust  = Color.FromArgb(155, 48, 38);
    internal static readonly Color Coral = Color.FromArgb(230, 125, 102);
    internal static readonly Color Warm  = Color.FromArgb(225, 198, 158);
    internal static int Scale(double value, float scale) { return (int)Math.Round(value * scale); }
    internal static void Text(Graphics g, string value, Font font, Color color, Rectangle rect, bool center) {
        g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
        using (SolidBrush br = new SolidBrush(color))
        using (StringFormat sf = new StringFormat(StringFormatFlags.NoWrap)) {
            sf.Alignment = center ? StringAlignment.Center : StringAlignment.Near;
            sf.LineAlignment = StringAlignment.Center;
            sf.HotkeyPrefix = HotkeyPrefix.None;
            g.DrawString(value, font, br, rect, sf);
        }
    }
}

internal sealed class InkLabel : Control {
    public bool Center = false;
    public InkLabel() {
        SetStyle(ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.SupportsTransparentBackColor | ControlStyles.AllPaintingInWmPaint, true);
        BackColor = Palette.Ink;
        TabStop = false;
    }
    protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }
    protected override void OnForeColorChanged(EventArgs e) { Invalidate(); base.OnForeColorChanged(e); }
    protected override void OnPaint(PaintEventArgs e) {
        e.Graphics.Clear(BackColor);
        Palette.Text(e.Graphics, Text, Font, ForeColor, ClientRectangle, Center);
    }
}

internal sealed class Options {
    public readonly Dictionary<string,string> Values = new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
    public static readonly string[] Keys = {
        "Screen","FontSize","TextSpeed","AutoDialogue",
        "DialogueLayout","PortraitSize","DialogueAlpha","StoryHintMode",
        "BattleSpeed","DefaultAutoBattle","BGM","SE","BGSVol","BattleSEVol","UISeVol","UISeStyle",
        "MoveKeys","ActionKey","Mouse","AlwaysRun","AutoSave","UIAnim","ShakeStrength","EnvFx"
    };
    public const string Reserved = "CXZQ";
    private static readonly string[] Defaults = {
        "auto","standard","0","0",
        "smart","standard","86","brief",
        "1","0","80","90","85","100","90","immersive",
        "WSAD","E","1","0","1","1","100","high"
    };
    public string this[string key] { get { return Values[key]; } set { Values[key]=value; } }
    public Options() { Reset(); }
    public void Reset() {
        for (int i=0; i<Keys.Length; i++) Values[Keys[i]]=Defaults[i];
    }
    public static bool ValidKeys(string s) {
        if (s.Length != 5) return false;
        for (int i=0; i<s.Length; i++) {
            char c = s[i];
            if (c<'A' || c>'Z' || Reserved.IndexOf(c)>=0 || s.IndexOf(c)!=i) return false;
        }
        return true;
    }
    public void Load(string path) {
        if (!File.Exists(path)) return;
        bool inside = false;
        foreach (string raw in File.ReadAllLines(path, Encoding.UTF8)) {
            string line = raw.Trim();
            if (line.StartsWith("[")) inside = line.Equals("[Options]",StringComparison.OrdinalIgnoreCase);
            int eq=line.IndexOf('=');
            if (!inside || eq<1) continue;
            string k=line.Substring(0,eq).Trim(), v=line.Substring(eq+1).Trim();
            if (Values.ContainsKey(k)) Values[k]=v;
        }
        string letters=(this["MoveKeys"]+this["ActionKey"]).ToUpperInvariant();
        if (this["MoveKeys"].Length!=4 || !ValidKeys(letters)) letters="WSADE";
        this["MoveKeys"]=letters.Substring(0,4);
        this["ActionKey"]=letters.Substring(4);
        for (int i=0; i<Keys.Length; i++) {
            string k = Keys[i];
            string s = this[k];
            int n;
            bool bad = false;
            if (k=="Screen") bad = Array.IndexOf(new string[]{"auto","1","2","3","full"},s)<0;
            else if (k=="FontSize") bad = Array.IndexOf(new string[]{"small","standard","large"},s)<0;
            else if (k=="TextSpeed") bad = (s!="0" && s!="1" && s!="2");
            else if (k=="DialogueLayout") bad = Array.IndexOf(new string[]{"smart","compact","bottom"},s)<0;
            else if (k=="PortraitSize") bad = Array.IndexOf(new string[]{"small","standard","large"},s)<0;
            else if (k=="DialogueAlpha") bad = (!Int32.TryParse(s,out n) || n<55 || n>98);
            else if (k=="StoryHintMode") bad = Array.IndexOf(new string[]{"immersion","brief","persistent"},s)<0;
            else if (k=="UISeStyle") bad = Array.IndexOf(new string[]{"immersive","original","silent"},s)<0;
            else if (k=="BattleSpeed") bad = (s!="1" && s!="2" && s!="3");
            else if (k=="BGM"||k=="SE"||k=="BGSVol"||k=="BattleSEVol"||k=="UISeVol") bad = (!Int32.TryParse(s,out n) || n<0 || n>100);
            else if (k=="ShakeStrength") bad = Array.IndexOf(new string[]{"100","50","0"},s)<0;
            else if (k=="EnvFx") bad = Array.IndexOf(new string[]{"high","low","off"},s)<0;
            else if (k=="AutoDialogue"||k=="DefaultAutoBattle"||k=="Mouse"||k=="AlwaysRun"||k=="AutoSave"||k=="UIAnim") bad = (s!="0" && s!="1");
            if (bad) this[k]=Defaults[i];
        }
    }
    public void Save(string path) {
        // Replace the known settings in place, retaining keys added by later plugins.
        List<string> result=new List<string>();
        bool inside=false, written=false;
        if (File.Exists(path)) {
            foreach (string raw in File.ReadAllLines(path, Encoding.UTF8)) {
                string line=raw.Trim();
                if (line.StartsWith("[")) {
                    inside=line.Equals("[Options]",StringComparison.OrdinalIgnoreCase);
                    if (inside && !written) { AppendSection(result); written=true; continue; }
                }
                int eq=line.IndexOf('=');
                if (inside && eq>0 && Values.ContainsKey(line.Substring(0,eq).Trim())) continue;
                result.Add(raw);
            }
        }
        if (!written) AppendSection(result);
        string temp=path+"."+Guid.NewGuid().ToString("N")+".tmp";
        try {
            File.WriteAllLines(temp,result.ToArray(),new UTF8Encoding(false));
            if (File.Exists(path)) File.Replace(temp,path,null);
            else File.Move(temp,path);
        } finally {
            if (File.Exists(temp)) File.Delete(temp);
        }
    }
    private void AppendSection(List<string> lines) {
        lines.Add("[Options]");
        foreach(string key in Keys) lines.Add(key+"="+this[key]);
    }
}

internal sealed class InkButton : Button {
    public string Kind = "choice";
    private bool hover;
    private bool selected;
    public bool Active { get { return selected; } set { selected=value; Invalidate(); } }
    public InkButton() {
        FlatStyle=FlatStyle.Flat;
        FlatAppearance.BorderSize=0;
        Cursor=Cursors.Hand;
        DoubleBuffered=true;
        UseVisualStyleBackColor=false;
        BackColor=Palette.Ink;
        ForeColor=Palette.Paper;
    }
    protected override void OnMouseEnter(EventArgs e) { hover=true; Invalidate(); base.OnMouseEnter(e); }
    protected override void OnMouseLeave(EventArgs e) { hover=false; Invalidate(); base.OnMouseLeave(e); }
    protected override void OnPaint(PaintEventArgs e) {
        Graphics g=e.Graphics;
        Color fill=hover ? Palette.Line : Color.FromArgb(29,35,38);
        Color stroke=hover ? Palette.Muted : Color.FromArgb(40,46,49);
        Color text=Palette.Paper;
        Rectangle box=ClientRectangle;
        if (Kind=="primary") {
            fill=hover ? Color.FromArgb(183,56,42) : Palette.Rust;
            stroke=hover ? Palette.Coral : Palette.Rust;
            text=Color.White;
        } else if (Kind=="reset" || Kind=="switch") {
            fill=Palette.Ink; stroke=Palette.Ink;
            text=hover ? Color.White : (Kind=="reset" ? Palette.Muted : Palette.Paper);
        } else if (selected) {
            fill=Color.FromArgb(46,42,38);
            stroke=Color.FromArgb(52,58,60);
            text=Palette.Warm;
        }
        g.Clear(fill);
        if (Kind=="choice") {
            if (selected) {
                using(SolidBrush sb=new SolidBrush(Palette.Warm)) g.FillRectangle(sb, 8, Height-3, Width-16, 2);
            } else if (hover) {
                using(Pen p=new Pen(stroke)) g.DrawLine(p, 8, Height-2, Width-9, Height-2);
            }
        } else {
            using(Pen p=new Pen(stroke)) g.DrawRectangle(p,0,0,Width-1,Height-1);
        }
        if (Kind=="switch") {
            int side=(int)(Height*.50), y=(Height-side)/2;
            using (SolidBrush b=new SolidBrush(Active ? Palette.Rust : Palette.Panel)) g.FillRectangle(b,1,y,side,side);
            using (Pen p=new Pen(Active ? Palette.Coral : (hover ? Palette.Paper : Palette.Muted))) g.DrawRectangle(p,1,y,side,side);
            if (Active) {
                g.SmoothingMode=SmoothingMode.AntiAlias;
                using(Pen p=new Pen(Palette.Paper,Math.Max(1,side/9f)))
                    g.DrawLines(p,new PointF[]{new PointF(1+side*.21f,y+side*.51f),new PointF(1+side*.43f,y+side*.73f),new PointF(1+side*.82f,y+side*.26f)});
            }
            box.X=side+(int)(Height*.30); box.Width-=box.X;
        }
        Palette.Text(g,Text,Font,text,box,Kind!="switch");
        if (Focused && ShowFocusCues) ControlPaint.DrawFocusRectangle(g,Rectangle.Inflate(ClientRectangle,-3,-3),text,fill);
    }
}

internal sealed class Level : Control {
    public Action<int> Changed;
    private int current;
    public int Value { get {return current;} set {current=value; Invalidate();} }
    private int EndX { get { return Width-(int)(Height*1.75); } }
    public Level() {
        SetStyle(ControlStyles.Selectable|ControlStyles.UserPaint|ControlStyles.OptimizedDoubleBuffer,true);
        TabStop=true;
        BackColor=Palette.Ink;
        Cursor=Cursors.Hand;
    }
    private void Set(int v) {
        Value=Math.Max(0,Math.Min(100,v));
        Changed(Value);
    }
    private void SetPoint(int x) {
        int left=Height/4;
        Set((int)Math.Round(100.0*(x-left)/(EndX-left)));
    }
    protected override void OnMouseDown(MouseEventArgs e) {
        base.OnMouseDown(e);
        if(e.Button==MouseButtons.Left) {Focus(); Capture=true; SetPoint(e.X);}
    }
    protected override void OnMouseMove(MouseEventArgs e) {
        if(Capture && e.Button==MouseButtons.Left) SetPoint(e.X);
    }
    protected override void OnMouseUp(MouseEventArgs e) {Capture=false; base.OnMouseUp(e);}
    protected override bool IsInputKey(Keys key) {
        if (key>=Keys.Left && key<=Keys.Down) return true;
        return base.IsInputKey(key);
    }
    protected override void OnKeyDown(KeyEventArgs e) {
        switch(e.KeyCode) {
            case Keys.Left: case Keys.Down: Set(Value-5); break;
            case Keys.Right: case Keys.Up: Set(Value+5); break;
            case Keys.Home: Set(0); break;
            case Keys.End: Set(100); break;
            default: base.OnKeyDown(e); return;
        }
        e.Handled=true;
    }
    protected override void OnGotFocus(EventArgs e) {base.OnGotFocus(e); Invalidate();}
    protected override void OnLostFocus(EventArgs e) {base.OnLostFocus(e); Invalidate();}
    protected override void OnPaint(PaintEventArgs e) {
        Graphics g=e.Graphics;
        g.Clear(BackColor);
        int radius=Height/5, left=Height/4, cy=Height/2, cx=left+(EndX-left)*Value/100;
        using(Pen p=new Pen(Palette.Line,Math.Max(2,Height/11))) g.DrawLine(p,left,cy,EndX,cy);
        using(Pen p=new Pen(Palette.Coral,Math.Max(2,Height/11))) g.DrawLine(p,left,cy,cx,cy);
        g.SmoothingMode=SmoothingMode.AntiAlias;
        using(SolidBrush b=new SolidBrush(Palette.Paper)) g.FillEllipse(b,cx-radius,cy-radius,radius*2,radius*2);
        Palette.Text(g,Value.ToString(),Font,Palette.Paper,new Rectangle(EndX+Height/3,0,Width-EndX-Height/3,Height),true);
        if (Focused && ShowFocusCues) ControlPaint.DrawFocusRectangle(g,Rectangle.Inflate(ClientRectangle,-1,-1),Palette.Paper,BackColor);
    }
}

internal sealed class Launcher : Form {
    const int WidthUnits=1020, HeightUnits=644, LeftEdge=432, RightEdge=984;
    private readonly Options prefs = new Options();
    private readonly List<Action> redraw = new List<Action>();
    private readonly string folder = AppDomain.CurrentDomain.BaseDirectory;
    private readonly string config;
    private readonly Bitmap art;
    private readonly float zoom;
    private readonly Font body, small, headline, startFont, keyFont;
    private InkLabel status,confirmHint;
    private InkButton play;
    private int pending=-1;
    private string Letters { get {return prefs["MoveKeys"]+prefs["ActionKey"];} }

    [DllImport("user32.dll")] private static extern bool SetProcessDPIAware();
    [DllImport("dwmapi.dll")] private static extern int DwmSetWindowAttribute(IntPtr h, int i, ref int v, int cb);
    private readonly PrivateFontCollection pfc = new PrivateFontCollection();
    private FontFamily uiFam = null;
    private FontFamily uiFamMed = null;

    private void LoadBundledFonts() {
        string[] roots = new string[] {
            Path.Combine(folder, "Fonts"),
            Path.GetFullPath(Path.Combine(folder, "..", "..", "..", "vendor", "fonts", "lxgw-wenkai"))
        };
        string foundDir = null;
        foreach (string r in roots) {
            if (File.Exists(Path.Combine(r, "LXGWWenKai-Regular.ttf"))) { foundDir = r; break; }
        }
        if (foundDir == null) return;
        foreach (string fn in new string[] { "LXGWWenKai-Regular.ttf", "LXGWWenKai-Medium.ttf" }) {
            string p = Path.Combine(foundDir, fn);
            if (File.Exists(p)) pfc.AddFontFile(p);
        }
        foreach (FontFamily ff in pfc.Families) {
            string n = ff.GetName(1033);
            if (n == "LXGW WenKai Medium") uiFamMed = ff;
            else if (n == "LXGW WenKai") uiFam = ff;
        }
        if (uiFam == null && pfc.Families.Length > 0) uiFam = pfc.Families[0];
        if (uiFamMed == null) uiFamMed = uiFam;
    }

    private int S(double v) {return Palette.Scale(v,zoom);}
    private Rectangle Box(double x, double y, double w, double h) {return new Rectangle(S(x),S(y),S(x+w)-S(x),S(y+h)-S(y));}
    private Font Face(bool med, float size) {
        FontFamily fam = med ? uiFamMed : uiFam;
        if (fam != null) return new Font(fam, size * zoom, FontStyle.Regular, GraphicsUnit.Pixel);
        return new Font("Microsoft YaHei UI", size * zoom, FontStyle.Regular, GraphicsUnit.Pixel);
    }
    private void Add(Control control, int x,int y,int w,int h) {
        control.Bounds=Box(x,y,w,h);
        Controls.Add(control);
    }
    private InkLabel Caption(string text,int x,int y,int w,int h,Font font,Color color) {
        InkLabel l=new InkLabel();
        l.Text=text;
        l.Font=font;
        l.ForeColor=color;
        Add(l,x,y,w,h);
        return l;
    }
    private InkButton Make(string text,string kind,int x,int y,int w,int h,Action click) {
        InkButton b=new InkButton();
        b.Text=text;
        b.Kind=kind;
        b.Font=body;
        b.Click+=delegate { if(kind!="key" && pending>=0) CancelKey(); click(); };
        Add(b,x,y,w,h);
        return b;
    }
    private void Group(string key, int x,int y,int width, params string[] args) {
        int count=args.Length/2;
        for(int i=0; i<count; ++i) {
            int x0=x+(width+5)*i/count, x1=x+(width+5)*(i+1)/count-5;
            string value=args[2*i];
            InkButton b=Make(args[2*i+1],"choice",x0,y,x1-x0,31,delegate {prefs[key]=value; UpdateAll();});
            b.AccessibleName=key+" "+b.Text;
            redraw.Add(delegate {b.Active=prefs[key]==value;});
        }
    }
    private void Toggle(string key,string caption,int x,int y,int width) {
        InkButton b=Make(caption,"switch",x,y,width,32,delegate {prefs[key]=prefs[key]=="1"?"0":"1"; UpdateAll();});
        redraw.Add(delegate {b.Active=prefs[key]=="1"; b.AccessibleName=caption+(b.Active?" 已开启":" 已关闭");});
    }
    private void Volume(string key,string title,int x,int y,int width) {
        Level bar=new Level();
        bar.Font=body;
        bar.AccessibleName=title;
        bar.Changed=delegate(int n) {prefs[key]=n.ToString(); CancelKey();};
        Add(bar,x,y,width,30);
        redraw.Add(delegate {bar.Value=int.Parse(prefs[key]);});
    }
    private InkLabel Hint(string key,string action,int x,int y,int keyWidth) {
        InkLabel l=Caption(key,x,y,keyWidth,25,body,Palette.Warm);
        Caption(action,x+keyWidth,y,160,25,small,Palette.Muted);
        return l;
    }
    private void UpdateAll() {
        foreach(Action a in redraw) a();
        confirmHint.Text="空格 / "+prefs["ActionKey"];
    }
    private void Note(string msg,bool error) {
        status.Text=msg;
        status.ForeColor=error ? Palette.Coral : Palette.Muted;
    }
    private void CancelKey() {
        pending=-1; UpdateAll();
        Note("点击字母改键，方向键始终可用",false);
    }
    private void BindKey(int i,string name,int x) {
        if (i==4) Caption(name,883,254,51,32,body,Palette.Muted);
        else Caption(name,x,254,30,32,body,Palette.Muted);
        InkButton b=Make("","key",x+32,254,47,32,delegate {
            if(pending==i) CancelKey();
            else {pending=i; UpdateAll(); Note("按新字母，Esc 取消",false);}
        });
        b.Font=keyFont;
        b.LostFocus+=delegate {if(pending==i) CancelKey();};
        redraw.Add(delegate {
            b.Text=pending==i?"?":Letters[i].ToString(); b.Active=pending==i;
            b.AccessibleName="设置"+name+"按键 "+b.Text;
        });
    }
    protected override bool ProcessCmdKey(ref Message msg,Keys key) {
        if(pending>=0) {
            if(key==Keys.Escape) {CancelKey();return true;}
            if(key==Keys.Tab || key==(Keys.Tab|Keys.Shift)) CancelKey();
            else if(key>=Keys.A && key<=Keys.Z) {
                char[] choices=Letters.ToCharArray();
                choices[pending]=(char)key;
                if(Options.Reserved.IndexOf((char)key)>=0) {Note("C、X、Z、Q 是保留键",true);return true;}
                if(!Options.ValidKeys(new string(choices))) {Note("按键已占用，请换一个字母",true);return true;}
                prefs["MoveKeys"]=new string(choices,0,4);
                prefs["ActionKey"]=choices[4].ToString();
                CancelKey(); return true;
            } else if(key!= (Keys.Alt|Keys.F4)) {Note("请选择英文字母，Esc 取消",true);return true;}
        }
        return base.ProcessCmdKey(ref msg,key);
    }
    private void Apply(bool launch) {
        try {
            prefs.Save(config);
            Note("设置已保存",false);
            if(!launch) return;
            string game=Path.Combine(folder,"Game.exe");
            if (!File.Exists(game)) {Note("同目录中未找到 Game.exe",true);return;}
            string fonts=Path.Combine(folder,"Fonts");
            if(!File.Exists(Path.Combine(fonts,"LXGWWenKai-Regular.ttf"))) {
                Note("缺少 Fonts\\LXGWWenKai-Regular.ttf",true);return;
            }
            Directory.CreateDirectory(Path.Combine(folder,"Save"));
            play.Enabled=false;
            ProcessStartInfo info=new ProcessStartInfo(game);
            info.WorkingDirectory=folder;
            info.UseShellExecute=false;
            using(Process p=Process.Start(info)) { }
            Close();
        } catch(Exception ex) {
            play.Enabled=true;
            MessageBox.Show(this,ex.Message,"无法保存设置或启动游戏",MessageBoxButtons.OK,MessageBoxIcon.Warning);
        }
    }
    protected override void OnHandleCreated(EventArgs e) {
        base.OnHandleCreated(e);
        try { int dark=1; DwmSetWindowAttribute(Handle,20,ref dark,4); }
        catch (DllNotFoundException) {} catch (EntryPointNotFoundException) {}
    }
    internal Launcher() {
        config=Path.Combine(folder,"Rainblood.ini");
        prefs.Load(config);
        AutoScaleMode=AutoScaleMode.None;
        FormBorderStyle=FormBorderStyle.FixedSingle;
        MaximizeBox=false;
        StartPosition=FormStartPosition.CenterScreen;
        BackColor=Palette.Ink;
        DoubleBuffered=true;
        Text="雨血：死镇   ·   v0.4.2";
        Icon=Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        LoadBundledFonts();
        Rectangle area=Screen.FromPoint(Cursor.Position).WorkingArea;
        using (Graphics desktop=Graphics.FromHwnd(IntPtr.Zero))
            zoom=Math.Min(desktop.DpiX/96f, Math.Min((area.Width-28f)/WidthUnits,(area.Height-68f)/HeightUnits));
        ClientSize=new Size(S(WidthUnits),S(HeightUnits));
        body=Face(false,14);
        small=Face(false,13);
        headline=Face(true,28);
        startFont=Face(true,19);
        keyFont=Face(true,16);
        using(Stream file=Assembly.GetExecutingAssembly().GetManifestResourceStream("Title.jpg"))
        using(Image image=Image.FromStream(file)) art=new Bitmap(image);
        SuspendLayout();
        Caption("游戏设置",LeftEdge+15,16,190,42,headline,Palette.Paper);
        Make("恢复默认","reset",895,22,89,32,delegate{prefs.Reset();CancelKey(); Note("已恢复默认，保存后生效",false);}).Font=small;

        Caption("画面",LeftEdge,72,56,31,body,Palette.Paper);
        Group("Screen",496,72,488,"auto","自适应","1","原始","2","2 倍","3","3 倍","full","全屏");
        Caption("字号",LeftEdge,114,56,31,body,Palette.Paper);
        Group("FontSize",496,114,196,"small","小","standard","标准","large","大");
        Caption("对白",712,114,52,31,body,Palette.Paper);
        Group("TextSpeed",768,114,216,"0","瞬显","1","快","2","缓");

        Caption("音乐",LeftEdge,156,56,30,body,Palette.Paper);
        Volume("BGM","音乐",496,156,196);
        Caption("环境",714,156,56,30,body,Palette.Paper);
        Volume("BGSVol","环境音量",772,156,212);

        Caption("战斗音",LeftEdge,196,62,30,body,Palette.Paper);
        Volume("BattleSEVol","战斗音量",496,196,196);
        Caption("UI 音",714,196,56,30,body,Palette.Paper);
        Volume("UISeVol","UI 音量",772,196,212);

        BindKey(0,"上",432);
        BindKey(1,"下",545);
        BindKey(2,"左",658);
        BindKey(3,"右",771);
        BindKey(4,"交互",905);

        Toggle("AlwaysRun","默认奔跑",432,298,128);
        Toggle("AutoSave","自动存档",572,298,128);
        Toggle("Mouse","鼠标菜单",712,298,128);
        Toggle("UIAnim","界面动效",852,298,132);

        Toggle("DefaultAutoBattle","默认自动战斗",432,338,154);
        Toggle("AutoDialogue","自动播对白",598,338,144);
        Caption("倍速",754,338,48,31,body,Palette.Paper);
        Group("BattleSpeed",804,338,180,"1","1×","2","2×","3","3×");

        Caption("气泡",LeftEdge,380,56,31,body,Palette.Paper);
        Group("DialogueLayout",496,380,196,"smart","智能","compact","紧凑","bottom","底栏");
        Caption("提示",712,380,52,31,body,Palette.Paper);
        Group("StoryHintMode",768,380,216,"immersion","沉浸","brief","简洁","persistent","常驻");

        Caption("音效",LeftEdge,418,56,28,small,Palette.Paper);
        Group("UISeStyle",496,418,196,"immersive","沉浸","original","原版","silent","静默");
        Caption("震动",712,418,52,28,small,Palette.Paper);
        Group("ShakeStrength",768,418,216,"100","强","50","柔","0","关");

        Caption("常用按键 · F6 自动战斗 · F7 调速 · 长按 Esc 跳片头",432,456,540,24,small,Palette.Warm);
        Hint("Shift","按住切换走跑",432,482,104);
        Hint("Tab","按住加速",432,506,104);
        confirmHint=Hint("空格 / E","确认与对话",432,530,104);
        Hint("F5 / F9","快存 / 双按快读",722,482,96);
        Hint("F8","双按读自动档",722,506,96);
        Hint("F1 / F12","回看 / 暂停",722,530,96);
        status=Caption("",432,568,221,48,small,Palette.Muted);
        Make("保存设置","choice",662,568,116,48,delegate{Apply(false);});
        play=Make("启动游戏","primary",793,568,191,48,delegate{Apply(true);});
        play.Font=startFont;
        CancelKey();
        ActiveControl=play;
        ResumeLayout(false);
    }
    protected override void OnPaint(PaintEventArgs e) {
        base.OnPaint(e);
        Graphics g=e.Graphics;
        g.InterpolationMode=InterpolationMode.HighQualityBicubic;
        g.PixelOffsetMode=PixelOffsetMode.HighQuality;
        g.DrawImage(art, Box(0,0,397,HeightUnits),0,0,(float)397*art.Height/HeightUnits,art.Height,GraphicsUnit.Pixel);
        using(Pen p=new Pen(Palette.Line)) {
            foreach(int y in new int[]{240,451,556}) g.DrawLine(p,S(LeftEdge),S(y),S(RightEdge),S(y));
            g.DrawLine(p,S(397),0,S(397),Height);
        }
        using(SolidBrush accent=new SolidBrush(Palette.Rust)) g.FillRectangle(accent, Box(432,29,5,25));
    }
    protected override void Dispose(bool disposing) {
        if (disposing && art!=null) {
            art.Dispose(); body.Dispose(); small.Dispose(); headline.Dispose(); startFont.Dispose(); keyFont.Dispose();
            pfc.Dispose();
        }
        base.Dispose(disposing);
    }
    [STAThread]
    private static int Main(string[] args) {
        SetProcessDPIAware();
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        bool preview=args.Length==2 && args[0]=="--preview";
        try {
            using(Launcher app=new Launcher()) {
                if(preview) {
                    app.Opacity=0;
                    app.ShowInTaskbar=false;
                    app.StartPosition=FormStartPosition.Manual;
                    app.Location=new Point(-32000,-32000);
                    app.Show();
                    Application.DoEvents();
                    using(Bitmap shot=new Bitmap(app.Width, app.Height)) {
                        app.DrawToBitmap(shot,new Rectangle(0,0,app.Width,app.Height));
                        shot.Save(args[1], ImageFormat.Png);
                    }
                } else Application.Run(app);
            }
            return 0;
        } catch(Exception err) {
            if (preview) File.WriteAllText(args[1]+".log",err.ToString());
            else MessageBox.Show(err.Message,"启动器错误",MessageBoxButtons.OK,MessageBoxIcon.Error);
            return 1;
        }
    }
}

