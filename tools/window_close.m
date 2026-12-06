// Loaded only by the native close test. Exercise the NSWindow close button
// in the test process itself, without accessibility access to other apps.
#import <Cocoa/Cocoa.h>
void Init_window_close(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        for (NSWindow *window in [NSApp windows]) {
            if (window.isVisible && window.contentView.bounds.size.width >= 320) {
                [window performClose:nil];
                return;
            }
        }
    });
}
