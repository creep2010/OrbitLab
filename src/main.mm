#import <Cocoa/Cocoa.h>
#include "physics.hpp"
#include <algorithm>
#include <random>

static NSColor* ink(unsigned c, double a=1) {
    return [NSColor colorWithSRGBRed:(c>>16)/255.0 green:((c>>8)&255)/255.0
                              blue:(c&255)/255.0 alpha:a];
}
static void box(NSRect r, unsigned color, double radius=0) {
    [ink(color) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:r xRadius:radius yRadius:radius] fill];
}
static void dot(Vec p,double r,NSColor *c) {
    [c setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(p.x-r,p.y-r,2*r,2*r)] fill];
}
static void glow(Vec p,double r,unsigned color,double alpha) {
    NSGradient *g = [[NSGradient alloc] initWithStartingColor:ink(color,alpha)
                                                endingColor:ink(color,0)];
    [g drawFromCenter:{p.x,p.y} radius:0 toCenter:{p.x,p.y} radius:r options:0];
}
static void label(NSString *s,double x,double y,double size,unsigned color,bool bold=false) {
    NSFont *font = [NSFont systemFontOfSize:size weight:bold?NSFontWeightSemibold:NSFontWeightRegular];
    [s drawAtPoint:{x,y} withAttributes:@{NSFontAttributeName:font,NSForegroundColorAttributeName:ink(color)}];
}

constexpr unsigned mint=0x70ecd2, white=0xf1f5ff, muted=0x94a4bd;
constexpr double panel=276;
constexpr double rates[]={0.25,1,2,5};
constexpr double masses[]={0.2,2,80,520};
struct Button { NSRect rect; int action; };

struct Burst { Impact hit; double age; };

static void ring(Vec p,double rx,double ry,unsigned color,double opacity,double width) {
    auto line=[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(p.x-rx,p.y-ry,2*rx,2*ry)];
    [ink(color,opacity) setStroke];
    line.lineWidth=width;
    [line stroke];
}

static void blackHole(Vec p,double r,double time) {
    glow(p,r*4.4,0xff6822,.44);
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *axes=[NSAffineTransform transform];
    [axes translateXBy:p.x yBy:p.y];
    [axes rotateByDegrees:-17];
    [axes concat];
    for(int i=0;i<16;++i) {
        double a=r*(1.15+.09*i);
        ring({},a,a*.24,i<6?0xffdb94:0xff691e,.75-i*.041,std::max(.7,r*.06));
    }
    dot({},r,ink(0x02030a));
    ring({},r,r,0xffa140,.85,r*.14);
    ring({},r*.99,r*.99,0xfff6d4,1,r*.055);
    for(int i=0;i<140;++i) {
        double a=r*(1.15+(i*47%97)*.012);
        double angle=i*2.39+time*2*r/a;
        Vec q{a*std::cos(angle),.24*a*std::sin(angle)};
        if(q.y>=0 || q.length()>r) dot(q,std::max(.6,r*.035),ink(0xffe6ae,.8));
    }
    [NSGraphicsContext restoreGraphicsState];
}

static void explosion(Vec p,double radius,double age,bool capture) {
    double t=age/.85;
    double size=radius*(.75+2.7*t);
    unsigned color=capture?0xff984d:0xffda90;
    glow(p,size*1.6,color,.85*(1-t));
    ring(p,size,size,color,.9*(1-t),2.5*(1-t));
    for(int j=0;j<52;++j) {
        double angle=j*2.39996;
        Vec dir{std::cos(angle),std::sin(angle)};
        double d=size*(.52+(j*13%31)*.026);
        dot(p+dir*d,1.9*(1-t),ink(j%2?color:white,1-t));
    }
}

@interface OrbitView : NSView {
    World world;
    int scene, type, rate, selected;
    bool follow, namesOn;
    std::vector<Burst> bursts;
    bool paused, trails, aiming, panning;
    Vec start, cursor, pan, last;
    double zoom, previous, debt;
    std::vector<Button> buttons;
}
- (void)resetScene:(int)n;
- (void)tick:(NSTimer*)timer;
@end

@implementation OrbitView
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (void)resetScene:(int)n {
    scene=n;
    world.prepareScene(n);
    selected=world.bodies.empty()?0:world.bodies.front().uid;
    follow=false; namesOn=true; bursts.clear();
    zoom=1; pan={}; rate=1; type=n==2?2:1;
    paused=n==3; aiming=panning=false; trails=true; debt=0;
}
- (double)scaleFactor {
    return zoom*std::min((self.bounds.size.width-panel)/760,(self.bounds.size.height-104)/700);
}
- (Vec)screen:(Vec)p {
    Vec center{(self.bounds.size.width-panel)/2,self.bounds.size.height/2};
    if(follow) {
        if(auto *b=world.find(selected)) return center+(p-b->position)*[self scaleFactor];
    }
    return center+pan+p*[self scaleFactor];
}
- (Vec)toWorld:(Vec)p {
    return (p-[self screen:Vec{}])*(1/[self scaleFactor]);
}
- (void)tick:(NSTimer*)timer {
    double now=NSProcessInfo.processInfo.systemUptime;
    if(previous && !paused && !aiming) {
        debt+=std::min(0.08,now-previous)*rates[rate];
        for(auto& burst:bursts) burst.age+=std::min(.08,now-previous);
        bursts.erase(std::remove_if(bursts.begin(),bursts.end(),
            [](const Burst& b){return b.age>=.85;}),bursts.end());
        while(debt>=World::dt) {
            world.step();
            for(auto hit:world.impacts) {
                if(selected==hit.absorbed) selected=hit.survivor;
                bursts.push_back({hit,0});
            }
            debt-=World::dt;
        }
        self.needsDisplay=YES;
    }
    previous=now;
}
- (Body)candidate {
    Vec v=([self toWorld:cursor]-start)*0.85;
    Body b{start,v,masses[type],type>=2?0xffbd63u:type==1?0x69edcau:0xa9d6ffu,type==2};
    b.hole=type==3;
    return b;
}
- (void)button:(NSString*)title rect:(NSRect)r action:(int)action active:(BOOL)on {
    buttons.push_back({r,action});
    box(r,on?mint:0x202c41,8);
    NSFont *f=[NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
    NSDictionary *attrs=@{NSFontAttributeName:f, NSForegroundColorAttributeName:ink(on?0x082329:white)};
    NSSize sz=[title sizeWithAttributes:attrs];
    [title drawAtPoint:{NSMidX(r)-sz.width/2,NSMidY(r)-sz.height/2} withAttributes:attrs];
}
- (void)drawRect:(NSRect)dirty {
    double w=self.bounds.size.width-panel,h=self.bounds.size.height,k=[self scaleFactor];
    buttons.clear();
    box(self.bounds,0x060b17);
    [NSGraphicsContext saveGraphicsState];
    NSRectClip(NSMakeRect(0,0,w,h));
    glow({w*.22,h*.3},w*.63,0x213d78,.24);
    glow({w*.84,h*.74},w*.54,0x493073,.19);
    std::mt19937 rng(43);
    for(int i=0;i<1150;++i) {
        double x=(rng()%10000)*w/10000,y=(rng()%10000)*h/10000;
        double r=(rng()%100)/100.;
        dot({x,y},.32+r*r*.86,ink(0xc3d8ff,.14+.58*r));
    }
    if(trails) for(const Body &b:world.bodies) {
        if(b.trail.empty()) continue;
        for(size_t i=0;i<b.trail.size();i+=10) {
            NSBezierPath *path=[NSBezierPath bezierPath];
            for(size_t j=i;j<=std::min(i+10,b.trail.size());++j) {
                Vec p=[self screen:j==b.trail.size()?b.position:b.trail[j]];
                if(j==i) [path moveToPoint:{p.x,p.y}];
                else [path lineToPoint:{p.x,p.y}];
            }
            [ink(b.color,.07+.73*i/b.trail.size()) setStroke];
            path.lineWidth=1.5; [path stroke];
        }
    }
    for(const Body &b:world.bodies) {
        Vec p=[self screen:b.position];
        double r=std::max(2.,b.radius()*k);
        if(b.hole) blackHole(p,r,world.steps*World::dt);
        else {
            glow(p,r*(b.star?4.7:3.3),b.color,b.star?.36:.29);
            if(b.star) glow(p,r*1.65,b.color,.8);
            dot(p,r,ink(b.color));
            [NSGraphicsContext saveGraphicsState];
            [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(p.x-r,p.y-r,2*r,2*r)] addClip];
            if(b.star) glow(p,r*1.3,0xfffee1,1);
            else glow(p+Vec{r*.62,r*.46},r*1.65,0x000722,.96);
            glow(p-Vec{r*.38,r*.45},r*.85,0xffffff,.56);
            [NSGraphicsContext restoreGraphicsState];
        }
        bool active=b.uid==selected;
        if(active) ring(p,r+7,r+7,mint,.8,1.2);
        if(namesOn || active) {
            NSString *title=[NSString stringWithUTF8String:b.name.c_str()];
            double tx=p.x+r+12;
            if(tx+94>w) tx=p.x-r-92;
            double ty=p.y-9;
            if(b.hole) {tx=p.x-30; ty=p.y-r-35;}
            if(ty>73 && ty<h-43) label(title,tx,ty,12,active?mint:white,active);
        }
    }
    for(auto& b:bursts)
        explosion([self screen:b.hit.position],k*b.hit.radius,b.age,b.hit.capture);
    if(aiming) {
        Body b=[self candidate];
        Vec p=[self screen:start];
        World future=world;
        future.bodies.push_back(b);
        size_t count=future.bodies.size();
        for(int i=0;i<480;++i) {
            future.step(false);
            if(future.bodies.size()!=count) break;
            if(i%10==0) dot([self screen:future.bodies.back().position],1.6,ink(white,.88));
        }
        [ink(mint) setStroke];
        [NSBezierPath strokeLineFromPoint:{p.x,p.y} toPoint:{cursor.x,cursor.y}];
        dot(p,b.radius()*k,ink(b.color,.75));
        dot(cursor,3,ink(mint));
        label([NSString stringWithFormat:@"v = %.1f",b.velocity.length()],cursor.x+10,cursor.y,13,white);
    }
    label(@"OrbitLab",24,20,24,white,true);
    label([NSString stringWithFormat:@"Тел  %zu      Слияний  %d      Время  %.1f      Масштаб  %.0f%%",
           world.bodies.size(),world.collisions,world.steps*World::dt,zoom*100],24,55,13,muted);
    if(paused || aiming) label(aiming?@"ПРИЦЕЛИВАНИЕ":@"Ⅱ   ПАУЗА",w-150,30,12,mint,true);
    if(world.bodies.empty()&&!aiming) label(@"Добавь первое тело щелчком",w/2-124,h/2,17,white,true);
    label(@"Клик по телу — выбор     •     Потяни на пустом месте — запуск     •     Пробел — пауза",22,h-35,13,muted);
    [NSGraphicsContext restoreGraphicsState];

    box(NSMakeRect(w,0,panel,h),0x101827);
    double x=w+18;
    double gap=std::clamp((h-610)/5,0.,20.);
    label(@"Сцена",x,15,16,white,true);
    NSArray *scenes=@[@"Планеты",@"Две звезды",@"Пустая сцена",@"Чёрная дыра"];
    for(int i=0;i<4;++i)
        [self button:scenes[i] rect:NSMakeRect(x+i%2*124,43+i/2*37,116,31) action:i active:i==scene];

    double y=124+gap;
    label(@"Добавить тело",x,y,16,white,true);
    NSArray *types=@[@"Астероид",@"Планета",@"Звезда",@"Чёрная дыра"];
    for(int i=0;i<4;++i)
        [self button:types[i] rect:NSMakeRect(x+i%2*124,y+28+i/2*37,116,31) action:4+i active:i==type];

    y+=110+gap;
    label(@"Скорость времени",x,y,16,white,true);
    for(int i=0;i<4;++i)
        [self button:[NSString stringWithFormat:@"%g×",rates[i]] rect:NSMakeRect(x+i*61,y+28,56,31) action:8+i active:i==rate];
    [self button:paused?@"Продолжить":@"Пауза" rect:NSMakeRect(x,y+66,116,31) action:12 active:paused];
    [self button:@"Сброс" rect:NSMakeRect(x+124,y+66,116,31) action:13 active:NO];

    y+=114+gap;
    box(NSMakeRect(x-5,y,250,146),0x172339,12);
    if(auto *b=world.find(selected)) {
        dot({x+14,y+20},5,ink(b->color));
        label([NSString stringWithUTF8String:b->name.c_str()],x+27,y+9,17,white,true);
        label(@"Масса",x+8,y+41,13,muted);
        label([NSString stringWithFormat:@"%.2f",b->mass],x+103,y+41,14,white,true);
        label(@"Скорость",x+8,y+66,13,muted);
        label([NSString stringWithFormat:@"%.2f ед./с",b->velocity.length()],x+103,y+66,14,white,true);
        [self button:@"÷2" rect:NSMakeRect(x+6,y+100,47,33) action:14 active:NO];
        [self button:@"×2" rect:NSMakeRect(x+59,y+100,47,33) action:15 active:NO];
        [self button:follow?@"Отпустить":@"Следить" rect:NSMakeRect(x+112,y+100,122,33) action:16 active:follow];
        label(@"Изменить массу",x+8,y+86,10,muted);
    } else {
        label(@"Объект не выбран",x+10,y+28,16,white,true);
        label(@"Щёлкни по телу на карте,",x+10,y+62,14,muted);
        label(@"чтобы изменить его массу.",x+10,y+84,14,muted);
    }
    y+=159+gap;
    [self button:@"Следы" rect:NSMakeRect(x,y,116,31) action:17 active:trails];
    [self button:@"Имена" rect:NSMakeRect(x+124,y,116,31) action:18 active:namesOn];
    [self button:@"Вернуть камеру" rect:NSMakeRect(x,y+38,240,31) action:19 active:NO];
    if(h-y>119) {
        label(@"Прокрутка — масштаб",x,y+84,12,muted);
        label(@"Правая кнопка — сдвиг",x,y+103,12,muted);
    }
}
- (Vec)point:(NSEvent*)e {
    NSPoint p=[self convertPoint:e.locationInWindow fromView:nil];
    return {p.x,p.y};
}
- (void)mouseDown:(NSEvent*)e {
    cursor=[self point:e];
    self.needsDisplay=YES;
    for(auto button:buttons) if(NSPointInRect(NSMakePoint(cursor.x,cursor.y),button.rect)) {
        int a=button.action;
        Body *b=world.find(selected);
        if(a<4) [self resetScene:a];
        else if(a<8) type=a-4;
        else if(a<12) rate=a-8;
        else if(a==12) paused=!paused;
        else if(a==13) [self resetScene:scene];
        else if((a==14 || a==15) && b) {
            if(a==14 && b->mass>=.02) b->mass/=2;
            if(a==15 && b->mass<=5000) b->mass*=2;
        }
        else if(a==16 && b) {
            if(follow) pan=b->position*(-[self scaleFactor]);
            follow=!follow;
        }
        else if(a==17) trails=!trails;
        else if(a==18) namesOn=!namesOn;
        else if(a==19) {follow=false;pan={};zoom=1;}
        return;
    }
    if(cursor.x>=self.bounds.size.width-panel) return;
    double closest=1e9;
    int pick=0;
    for(const Body &b:world.bodies) {
        double d=([self screen:b.position]-cursor).length();
        if(d<=std::max(12.,b.radius()*[self scaleFactor]+4) && d<closest) {
            closest=d;
            pick=b.uid;
        }
    }
    if(pick) {selected=pick; return;}
    if(world.bodies.size()>=48) {NSBeep();return;}
    start=[self toWorld:cursor]; aiming=true;
}
- (void)mouseDragged:(NSEvent*)e {cursor=[self point:e];self.needsDisplay=YES;}
- (void)mouseUp:(NSEvent*)e {
    if(!aiming) return;
    cursor=[self point:e];
    if(cursor.x<self.bounds.size.width-panel) {
        int uid=world.add([self candidate]);
        if(!follow) selected=uid;
    }
    aiming=false; self.needsDisplay=YES;
}
- (void)rightMouseDown:(NSEvent*)e {last=[self point:e];panning=!aiming;}
- (void)rightMouseDragged:(NSEvent*)e {
    if(!panning) return;
    if(follow) {
        if(auto *b=world.find(selected)) pan=b->position*(-[self scaleFactor]);
        follow=false;
    }
    Vec p=[self point:e]; pan=pan+(p-last);last=p;self.needsDisplay=YES;
}
- (void)rightMouseUp:(NSEvent*)e {panning=false;}
- (void)scrollWheel:(NSEvent*)e {
    Vec p=[self point:e];
    if(aiming||p.x>=self.bounds.size.width-panel) return;
    Vec anchor=[self toWorld:p];
    zoom=std::clamp(zoom*std::exp(e.scrollingDeltaY*(e.hasPreciseScrollingDeltas?.009:.09)),.12,6.);
    if(!follow) pan=pan+(p-[self screen:anchor]);
    self.needsDisplay=YES;
}
- (void)keyDown:(NSEvent*)e {
    if(e.keyCode==49) paused=!paused;
    else if(e.keyCode==53) aiming=false;
    else if(e.keyCode==15) [self resetScene:scene];
    else if(e.keyCode==17) trails=!trails;
    else [super keyDown:e];
    self.needsDisplay=YES;
}
@end

@interface Delegate : NSObject <NSApplicationDelegate>
@property(strong) NSWindow *window;
@end
@implementation Delegate
- (void)applicationDidFinishLaunching:(NSNotification*)note {
    self.window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,1140,760)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable|NSWindowStyleMaskMiniaturizable
        backing:NSBackingStoreBuffered defer:NO];
    self.window.title=@"OrbitLab 2 — Гравитация";
    self.window.releasedWhenClosed=NO;
    self.window.contentMinSize=NSMakeSize(900,610);
    self.window.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    OrbitView *view=[[OrbitView alloc] initWithFrame:self.window.contentView.bounds];
    [view resetScene:3];
    self.window.contentView=view;
    [self.window center];
    [self.window makeKeyAndOrderFront:nil];
    [self.window makeFirstResponder:view];
    [NSApp activateIgnoringOtherApps:YES];
    [NSTimer scheduledTimerWithTimeInterval:1./60 target:view selector:@selector(tick:) userInfo:nil repeats:YES];
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication*)app {return YES;}
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        NSApplication *app=[NSApplication sharedApplication];
        if(argc==2 && !strcmp(argv[1],"--preview")) {
            OrbitView *view=[[OrbitView alloc] initWithFrame:NSMakeRect(0,0,1140,760)];
            [view resetScene:3];
            NSBitmapImageRep *bmp=[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:nil pixelsWide:1140 pixelsHigh:760 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
            NSGraphicsContext *ctx=[NSGraphicsContext graphicsContextWithBitmapImageRep:bmp];
            NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithCGContext:ctx.CGContext flipped:YES];
            NSAffineTransform *t=[NSAffineTransform transform];
            [t translateXBy:0 yBy:760]; [t scaleXBy:1 yBy:-1]; [t concat];
            [view drawRect:view.bounds];
            return [[bmp representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:@"preview.png" atomically:YES]?0:1;
        }
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        Delegate *delegate=[Delegate new];
        app.delegate=delegate;
        [app run];
    }
}
