/* SPDX-License-Identifier: MIT */
#include <X11/Xlib.h>
#include <X11/extensions/Xfixes.h>
#include <errno.h>
#include <poll.h>
#include <stdio.h>
#include <unistd.h>

int main(void)
{
    const int width = 1536, exposed = 1006, height = 2048;
    Display *d = XOpenDisplay(NULL);
    int major = 5, minor = 0;
    if (!d || DisplayWidth(d, DefaultScreen(d)) != width ||
        DisplayHeight(d, DefaultScreen(d)) != height ||
        !XFixesQueryVersion(d, &major, &minor) || major < 5)
        return 1;

    Window root = DefaultRootWindow(d);
    XSetWindowAttributes attr = {0};
    attr.background_pixel = BlackPixel(d, DefaultScreen(d));
    attr.override_redirect = True;
    attr.event_mask = ButtonPressMask | ButtonReleaseMask;
    Window cover = XCreateWindow(d, root, 0, exposed, width, height - exposed,
                                 0, CopyFromParent, InputOutput, CopyFromParent,
                                 CWBackPixel | CWOverrideRedirect | CWEventMask, &attr);
    XStoreName(d, cover, "X1 Fold covered area");
    XMapRaised(d, cover);
    /* Relative pointers may cross upward from the covered side, never downward. */
    XFixesCreatePointerBarrier(d, root, 0, exposed, width, exposed, BarrierNegativeY, 0, NULL);

    Window child, returned_root;
    int x, y, child_x, child_y;
    unsigned int buttons;
    if (XQueryPointer(d, root, &returned_root, &child, &x, &y, &child_x, &child_y, &buttons)
        && y >= exposed)
        XWarpPointer(d, None, root, 0, 0, 0, 0, x, exposed / 2);
    XSync(d, False);
    puts("READY");
    fflush(stdout);

    /* Closing the parent's pipe also releases the cover and barrier after a crash. */
    struct pollfd fds[] = {{STDIN_FILENO, POLLIN, 0}, {ConnectionNumber(d), POLLIN, 0}};
    for (;;) {
        if (poll(fds, 2, -1) < 0) {
            if (errno == EINTR) continue;
            break;
        }
        if (fds[0].revents || (fds[1].revents & (POLLERR | POLLHUP | POLLNVAL))) break;
        while (XPending(d)) {
            XEvent event;
            XNextEvent(d, &event);
        }
    }
    XCloseDisplay(d);
    return 0;
}
