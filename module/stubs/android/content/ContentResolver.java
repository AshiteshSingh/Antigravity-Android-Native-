package android.content;
import android.database.ContentObserver;
import android.net.Uri;
import android.os.Bundle;
public abstract class ContentResolver {
    public final void registerContentObserver(Uri uri, boolean notifyForDescendants, ContentObserver observer, int userHandle) {}
    public final Bundle call(String authority, String method, String arg, Bundle extras) { return null; }
    public final Bundle call(Uri uri, String method, String arg, Bundle extras) { return null; }
}
