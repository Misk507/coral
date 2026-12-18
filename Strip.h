#import <AppKit/AppKit.h>
#import <dlfcn.h>

@interface NSTouchBarItem (CoralTray)
+ (void)addSystemTrayItem:(NSTouchBarItem *)item;
+ (void)removeSystemTrayItem:(NSTouchBarItem *)item;
@end

typedef void (*CoralSetFunc)(NSString *, BOOL);
static inline void *CoralSymbol(const char *name) {
    static void *handle;
    if (!handle) handle = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation",RTLD_LAZY|RTLD_LOCAL);
    return handle ? dlsym(handle,name) : NULL;
}
static inline BOOL CoralAvailable(void) {
    return [NSTouchBarItem respondsToSelector:@selector(addSystemTrayItem:)] &&
           [NSTouchBarItem respondsToSelector:@selector(removeSystemTrayItem:)] &&
           CoralSymbol("DFRElementSetControlStripPresenceForIdentifier") != NULL;
}
static inline void CoralSet(NSString *name, BOOL flag) {
    CoralSetFunc f = (CoralSetFunc)CoralSymbol("DFRElementSetControlStripPresenceForIdentifier");
    if (f) f(name,flag);
}
