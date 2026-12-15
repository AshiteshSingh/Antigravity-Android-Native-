package android.database;
import android.net.Uri;
public abstract class ContentObserver {
    public final void dispatchChange(boolean selfChange, Uri uri) {}
}
