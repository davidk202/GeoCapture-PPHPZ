package org.pphpz.geocapture;
import android.Manifest;
import android.app.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.location.*;
import org.json.JSONObject;
import android.os.*;
import android.provider.MediaStore;
import android.view.*;
import android.webkit.*;
import android.widget.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.UUID;

public final class MainActivity extends Activity {
 private static final String ORIGIN="https://appassets.androidplatform.net";
 private static final int LOCATION=11, PICK=12, TAKE=13, SAVE=14;
 private WebView web;
 private static final int NATIVE_LOCATION=21;
 private final Handler gpsHandler=new Handler(Looper.getMainLooper());
 private LocationManager locationManager;
 private LocationListener locationListener;
 private Runnable locationTimeout, networkFallback;
 private String locationRequest;
 private Location bestLocation;
 private boolean waitingPermission;
 private ValueCallback<Uri[]> fileResult;
 private GeolocationPermissions.Callback geoResult;
 private String geoOrigin;
 private Uri cameraUri;
 private File cameraFile;
 private byte[] pendingSave;
 @Override public void onCreate(Bundle state){
  super.onCreate(state);
  web=new WebView(this);setContentView(web);
  if(Build.VERSION.SDK_INT>=35){web.setOnApplyWindowInsetsListener((v,i)->{android.graphics.Insets bars=i.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout());v.setPadding(bars.left,bars.top,bars.right,bars.bottom);return i;});}
  WebSettings s=web.getSettings();s.setJavaScriptEnabled(true);s.setDomStorageEnabled(true);s.setGeolocationEnabled(true);s.setAllowFileAccess(false);s.setAllowContentAccess(true);s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
  web.addJavascriptInterface(new Bridge(),"GeoNative");
  web.setWebViewClient(new WebViewClient(){
   @Override public WebResourceResponse shouldInterceptRequest(WebView w,WebResourceRequest req){
    Uri u=req.getUrl();
    if("https".equals(u.getScheme())&&"appassets.androidplatform.net".equals(u.getHost())){
     String p=u.getPath();if(p==null||!p.startsWith("/assets/")||p.contains(".."))return new WebResourceResponse("text/plain","UTF-8",404,"Not found",null,new ByteArrayInputStream(new byte[0]));
     String n=p.substring(8);if(n.isEmpty())n="index.html";
     try{String mime=n.endsWith(".js")?"application/javascript":n.endsWith(".css")?"text/css":n.endsWith(".png")?"image/png":n.endsWith(".jpg")?"image/jpeg":n.endsWith(".webmanifest")?"application/manifest+json":n.endsWith(".html")?"text/html":"text/plain";return new WebResourceResponse(mime,"UTF-8",getAssets().open(n));}catch(IOException e){return new WebResourceResponse("text/plain","UTF-8",404,"Not found",null,new ByteArrayInputStream(new byte[0]));}
    }
    return null;
   }
   @Override public boolean shouldOverrideUrlLoading(WebView w,WebResourceRequest r){
    Uri u=r.getUrl();if("https".equals(u.getScheme())&&"appassets.androidplatform.net".equals(u.getHost()))return false;
    if(r.isForMainFrame()&&("https".equals(u.getScheme())||"http".equals(u.getScheme()))){try{startActivity(new Intent(Intent.ACTION_VIEW,u));}catch(Exception e){msg("No browser available");}}
    return true;
   }
  });
  web.setWebChromeClient(new WebChromeClient(){
   @Override public void onGeolocationPermissionsShowPrompt(String origin,GeolocationPermissions.Callback callback){
    if(!ORIGIN.equals(origin)){callback.invoke(origin,false,false);return;}
    if(checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)==PackageManager.PERMISSION_GRANTED||checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION)==PackageManager.PERMISSION_GRANTED){callback.invoke(origin,true,false);return;}
    geoResult=callback;geoOrigin=origin;requestPermissions(new String[]{Manifest.permission.ACCESS_FINE_LOCATION,Manifest.permission.ACCESS_COARSE_LOCATION},LOCATION);
   }
   @Override public boolean onShowFileChooser(WebView v,ValueCallback<Uri[]> cb,FileChooserParams params){
    if(fileResult!=null)fileResult.onReceiveValue(null);fileResult=cb;
    if(params.isCaptureEnabled()){try{
      cameraFile=new File(getCacheDir(),"capture-"+UUID.randomUUID()+".jpg");cameraFile.createNewFile();
      cameraUri=Uri.parse("content://org.pphpz.geocapture.photos/"+cameraFile.getName());
      Intent i=new Intent(MediaStore.ACTION_IMAGE_CAPTURE);i.putExtra(MediaStore.EXTRA_OUTPUT,cameraUri);i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION|Intent.FLAG_GRANT_WRITE_URI_PERMISSION);i.setClipData(ClipData.newRawUri("photo",cameraUri));startActivityForResult(i,TAKE);return true;
    }catch(Exception e){msg("Camera unavailable; choose an existing photo.");}}
    try{Intent p=new Intent(Intent.ACTION_OPEN_DOCUMENT);p.setType("image/*");p.addCategory(Intent.CATEGORY_OPENABLE);startActivityForResult(p,PICK);}catch(Exception e){fileResult.onReceiveValue(null);fileResult=null;msg("No image picker available");}return true;
   }
  });
  web.loadUrl(ORIGIN+"/assets/index.html");
 }
 @Override public void onRequestPermissionsResult(int code,String[] p,int[] result){super.onRequestPermissionsResult(code,p,result);
  if(code==NATIVE_LOCATION&&waitingPermission){
   waitingPermission=false;
   if(hasLocationPermission())startLocation();
   else finishLocation(null,"Location permission denied. Allow precise location in Android Settings > Apps > GeoCapture PPHPZ > Permissions.");
  }
  if(code==LOCATION&&geoResult!=null){boolean allowed=checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)==PackageManager.PERMISSION_GRANTED||checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION)==PackageManager.PERMISSION_GRANTED;geoResult.invoke(geoOrigin,allowed,false);geoResult=null;}}
 private boolean hasLocationPermission(){
  return checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)==PackageManager.PERMISSION_GRANTED||
    checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION)==PackageManager.PERMISSION_GRANTED;
 }
 private void requestNativeLocation(String id){
  if(id==null||id.length()>200)return;
  if(locationRequest!=null)finishLocation(null,"Location request replaced by a new request.");
  locationRequest=id;
  if(hasLocationPermission()){startLocation();return;}
  waitingPermission=true;
  try{requestPermissions(new String[]{Manifest.permission.ACCESS_FINE_LOCATION,Manifest.permission.ACCESS_COARSE_LOCATION},NATIVE_LOCATION);}
  catch(Exception e){waitingPermission=false;finishLocation(null,"Location permission denied. Open App settings and allow location.");}
 }
 private void startLocation(){
  if(locationRequest==null)return;
  if(!hasLocationPermission()){finishLocation(null,"Location permission denied. Open App settings and allow location.");return;}
  locationManager=(LocationManager)getSystemService(LOCATION_SERVICE);
  if(locationManager==null){finishLocation(null,"Location services are unavailable on this device.");return;}
  boolean gps=false,network=false;
  try{gps=checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)==PackageManager.PERMISSION_GRANTED&&locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER);}catch(Exception ignored){}
  try{network=locationManager.isProviderEnabled(LocationManager.NETWORK_PROVIDER);}catch(Exception ignored){}
  if(!gps&&!network){finishLocation(null,"Turn on Android Location and enable precise location, then retry.");return;}
  final boolean preferGps=gps;
  bestLocation=null;
  locationListener=new LocationListener(){
   @Override public void onLocationChanged(Location l){
    if(locationRequest==null||l==null||!l.hasAccuracy()||l.getAccuracy()<0)return;
    if(SystemClock.elapsedRealtimeNanos()-l.getElapsedRealtimeNanos()>30000000000L)return;
    if(bestLocation==null||l.getAccuracy()<bestLocation.getAccuracy())bestLocation=l;
    if(!preferGps||l.getAccuracy()<=25){finishLocation(bestLocation,null);return;}
    if(networkFallback==null){
     networkFallback=()->finishLocation(bestLocation,null);
     gpsHandler.postDelayed(networkFallback,18000);
    }
   }
   @Override public void onProviderEnabled(String p){}
   @Override public void onProviderDisabled(String p){}
   @Override public void onStatusChanged(String p,int status,Bundle extras){}
  };
  int started=0;
  if(gps)try{locationManager.requestLocationUpdates(LocationManager.GPS_PROVIDER,1000,0,locationListener,Looper.getMainLooper());started++;}catch(Exception ignored){}
  if(network)try{locationManager.requestLocationUpdates(LocationManager.NETWORK_PROVIDER,1000,0,locationListener,Looper.getMainLooper());started++;}catch(Exception ignored){}
  if(started==0){finishLocation(null,"Cannot start Android location services. Check permissions and retry.");return;}
  locationTimeout=()->finishLocation(bestLocation,bestLocation==null?"No fresh location fix. Move outdoors with a clear view of the sky and retry.":null);
  gpsHandler.postDelayed(locationTimeout,35000);
 }
 private void clearLocation(){
  if(locationTimeout!=null)gpsHandler.removeCallbacks(locationTimeout);
  if(networkFallback!=null)gpsHandler.removeCallbacks(networkFallback);
  if(locationManager!=null&&locationListener!=null)try{locationManager.removeUpdates(locationListener);}catch(Exception ignored){}
  locationListener=null;locationTimeout=null;networkFallback=null;bestLocation=null;
 }
 private void finishLocation(Location l,String error){
  String id=locationRequest;locationRequest=null;waitingPermission=false;clearLocation();
  if(id==null)return;
  try{
   JSONObject data=new JSONObject();
   if(l==null||error!=null)data.put("error",error==null?"Location unavailable":error);
   else{
    data.put("latitude",l.getLatitude());data.put("longitude",l.getLongitude());
    data.put("accuracy",(double)l.getAccuracy());
    data.put("altitude",l.hasAltitude()?Double.valueOf(l.getAltitude()):JSONObject.NULL);
    data.put("provider",l.getProvider());
   }
   web.evaluateJavascript("window.GeoNativeLocationResult && window.GeoNativeLocationResult("+JSONObject.quote(id)+","+data.toString()+");",null);
  }catch(Exception ignored){}
 }
 @Override protected void onDestroy(){clearLocation();locationRequest=null;super.onDestroy();}
 @Override protected void onActivityResult(int code,int result,Intent data){super.onActivityResult(code,result,data);
  if((code==TAKE||code==PICK)&&fileResult!=null){Uri u=null;if(result==RESULT_OK){if(code==TAKE&&cameraFile!=null&&cameraFile.length()>0)u=cameraUri;else if(code==PICK&&data!=null)u=data.getData();}fileResult.onReceiveValue(u==null?null:new Uri[]{u});fileResult=null;}
  if(code==SAVE){if(result==RESULT_OK&&data!=null&&pendingSave!=null){try(OutputStream stream=getContentResolver().openOutputStream(data.getData())){if(stream==null)throw new IOException("No output stream");stream.write(pendingSave);msg("File saved");}catch(Exception e){msg("Save failed: "+e.getMessage());}}pendingSave=null;}
 }
 private void msg(String t){Toast.makeText(this,t,Toast.LENGTH_LONG).show();}
 private void save(String name,byte[] data,String mime){runOnUiThread(()->{if(pendingSave!=null){msg("Complete the current download first");return;}pendingSave=data;try{Intent i=new Intent(Intent.ACTION_CREATE_DOCUMENT);i.setType(mime.split(";")[0]);i.addCategory(Intent.CATEGORY_OPENABLE);i.putExtra(Intent.EXTRA_TITLE,name);startActivityForResult(i,SAVE);}catch(Exception e){pendingSave=null;msg("File save unavailable");}});}
 private final class Bridge{
  @JavascriptInterface public void getLocation(String id){runOnUiThread(()->requestNativeLocation(id));}
  @JavascriptInterface public void saveText(String name,String data,String mime){if(name.length()<200)save(name,data.getBytes(StandardCharsets.UTF_8),mime);}
  @JavascriptInterface public void savePhoto(String name,String uri){try{if(uri.startsWith("data:image/jpeg;base64,"))save(name,android.util.Base64.decode(uri.substring(uri.indexOf(',')+1),android.util.Base64.DEFAULT),"image/jpeg");}catch(Exception e){runOnUiThread(()->msg("Could not save photo"));}}
 }
 @Override public void onBackPressed(){if(web.canGoBack())web.goBack();else super.onBackPressed();}
}
