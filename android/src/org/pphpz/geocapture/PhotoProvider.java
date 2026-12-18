package org.pphpz.geocapture;
import android.content.*;
import android.database.*;
import android.net.Uri;
import android.os.ParcelFileDescriptor;
import android.provider.OpenableColumns;
import java.io.*;
public final class PhotoProvider extends ContentProvider {
 public boolean onCreate(){return true;}
 private File file(Uri u) throws FileNotFoundException {
  String n=u.getLastPathSegment();
  if(n==null||!n.matches("capture-[0-9a-f-]+\\.jpg"))throw new FileNotFoundException();
  return new File(getContext().getCacheDir(),n);
 }
 public ParcelFileDescriptor openFile(Uri u,String mode) throws FileNotFoundException {return ParcelFileDescriptor.open(file(u),ParcelFileDescriptor.parseMode(mode));}
 public Cursor query(Uri u,String[] projection,String selection,String[] args,String sort){
  try{File f=file(u);MatrixCursor c=new MatrixCursor(new String[]{OpenableColumns.DISPLAY_NAME,OpenableColumns.SIZE});c.addRow(new Object[]{f.getName(),f.length()});return c;}catch(Exception e){return null;}
 }
 public String getType(Uri u){return "image/jpeg";}
 public Uri insert(Uri u,ContentValues v){throw new UnsupportedOperationException();}
 public int update(Uri u,ContentValues v,String s,String[] a){throw new UnsupportedOperationException();}
 public int delete(Uri u,String s,String[] a){throw new UnsupportedOperationException();}
}
