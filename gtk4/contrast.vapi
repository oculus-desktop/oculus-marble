[CCode (cheader_filename = "contrast-wayland.h")]
namespace Marble.Wayland {
    [CCode (cname = "MarbleContrastFunc", has_target = true)]
    public delegate void ContrastFunc (bool dark_text);

    [Compact]
    [CCode (cname = "MarbleContrastWatch", free_function = "marble_contrast_watch_free")]
    public class ContrastWatch {
        [CCode (cname = "marble_contrast_watch_new")]
        public static ContrastWatch? create (Gtk.Widget widget, ContrastFunc func);
        [CCode (cname = "marble_contrast_watch_set_glass")]
        public void set_glass (double red, double green, double blue, double alpha);
    }
}
