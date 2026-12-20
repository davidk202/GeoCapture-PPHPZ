package org.pphpz.geocapture;
import android.Manifest;
import android.app.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.location.Location;
import android.location.LocationListener;
import android.location.LocationManager;
import android.provider.Settings;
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
 private ValueCallback<Uri[]> fileResult;
 private GeolocationPermissions.Callback geoResult;
 private String geoOrigin;
 private Uri cameraUri;
 private File cameraFile;
 private byte[] pendingSave;
 private static final int NATIVE_LOCATION=21;
 private final Handler gpsHandler=new Handler(Looper.getMainLooper());
 private LocationManager locationManager;
 private LocationListener locationListener;
 private Runnable locationTimeout,networkFallback;
 private String locationRequest;
 private Location bestLocation;
 private boolean waitingPermission;
 @Override public void onCreate(Bundle state){
  super.onCreate(state);
  web=new WebView(this);
  FrameLayout root=new FrameLayout(this);root.setBackgroundColor(android.graphics.Color.rgb(18,59,74));
  root.addView(web,new FrameLayout.LayoutParams(-1,-1));
  if(Build.VERSION.SDK_INT>=30){
   getWindow().setDecorFitsSystemWindows(false);
   getWindow().setStatusBarColor(android.graphics.Color.TRANSPARENT);
   getWindow().setNavigationBarColor(android.graphics.Color.TRANSPARENT);
   WindowInsetsController controller=getWindow().getInsetsController();
   if(controller!=null)controller.setSystemBarsAppearance(0,WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS|WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS);
   root.setOnApplyWindowInsetsListener((v,i)->{android.graphics.Insets bars=i.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout()|WindowInsets.Type.ime());v.setPadding(bars.left,bars.top,bars.right,bars.bottom);return WindowInsets.CONSUMED;});
  }
  setContentView(root);
  root.post(()->root.requestApplyInsets());
  WebSettings s=web.getSettings();s.setJavaScriptEnabled(true);s.setDomStorageEnabled(true);s.setGeolocationEnabled(true);s.setAllowFileAccess(false);s.setAllowContentAccess(true);s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
  web.addJavascriptInterface(new Bridge(),"GeoNative");
  GeolocationPermissions.getInstance().clear(ORIGIN);GeolocationPermissions.getInstance().clear(ORIGIN+"/");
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
    if(!ORIGIN.equals(origin)&&!(ORIGIN+"/").equals(origin)){callback.invoke(origin,false,false);return;}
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
    try{Intent p=new Intent(Intent.ACTION_OPEN_DOCUMENT);String mime="*/*";String[] accept=params.getAcceptTypes();if(accept!=null&&accept.length>0){String first=accept[0];if(first!=null&&first.startsWith("image/"))mime="image/*";else if(first!=null&&(first.equals("application/json")||first.equals(".json")))mime="application/json";}p.setType(mime);p.addCategory(Intent.CATEGORY_OPENABLE);startActivityForResult(p,PICK);}catch(Exception e){fileResult.onReceiveValue(null);fileResult=null;msg("No image picker available");}return true;
   }
  });
  web.loadUrl(ORIGIN+"/assets/index.html");
 }
 @Override public void onRequestPermissionsResult(int code,String[] p,int[] result){super.onRequestPermissionsResult(code,p,result);if(code==NATIVE_LOCATION&&waitingPermission){waitingPermission=false;if(hasLocationPermission())startLocation();else finishLocation(null,"Location permission denied. Allow precise location in Android Settings > Apps > GeoCapture > Permissions.");}if(code==LOCATION&&geoResult!=null){boolean allowed=checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)==PackageManager.PERMISSION_GRANTED||checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION)==PackageManager.PERMISSION_GRANTED;geoResult.invoke(geoOrigin,allowed,false);geoResult=null;}}
 private boolean hasLocationPermission(){return checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)==PackageManager.PERMISSION_GRANTED||checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION)==PackageManager.PERMISSION_GRANTED;}
 private void requestNativeLocation(String id){
  if(id==null||!id.matches("[a-zA-Z0-9_-]{1,100}")||web.getUrl()==null||!web.getUrl().startsWith(ORIGIN+"/assets/"))return;
  if(locationRequest!=null)finishLocation(null,"Location request replaced by a new request.");
  locationRequest=id;
  if(!hasLocationPermission()){waitingPermission=true;requestPermissions(new String[]{Manifest.permission.ACCESS_FINE_LOCATION,Manifest.permission.ACCESS_COARSE_LOCATION},NATIVE_LOCATION);return;}
  startLocation();
 }
 private void startLocation(){
  if(locationRequest==null)return;
  if(!hasLocationPermission()){finishLocation(null,"Location permission denied. Open App settings and allow location.");return;}
  locationManager=(LocationManager)getSystemService(LOCATION_SERVICE);
  if(locationManager==null){finishLocation(null,"Location services are unavailable on this device.");return;}
  boolean fine=checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)==PackageManager.PERMISSION_GRANTED;
  boolean gps=false,network=false;
  try{gps=fine&&locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER);}catch(Exception ignored){}
  try{network=locationManager.isProviderEnabled(LocationManager.NETWORK_PROVIDER);}catch(Exception ignored){}
  if(!gps&&!network){finishLocation(null,"Turn on Android Location and enable precise location, then retry.");return;}
  final boolean preferGps=gps;
  bestLocation=null;
  locationListener=new LocationListener(){
   public void onLocationChanged(Location loc){
    if(locationRequest==null||loc==null||!loc.hasAccuracy()||loc.getAccuracy()<0)return;
    if(SystemClock.elapsedRealtimeNanos()-loc.getElapsedRealtimeNanos()>30_000_000_000L)return;
    if(bestLocation==null||loc.getAccuracy()<bestLocation.getAccuracy())bestLocation=loc;
    if(!preferGps||loc.getAccuracy()<=25f){finishLocation(bestLocation,null);return;}
    if(networkFallback==null){networkFallback=()->{if(locationRequest!=null&&bestLocation!=null)finishLocation(bestLocation,null);};gpsHandler.postDelayed(networkFallback,18000);}
   }
   public void onProviderEnabled(String provider){}
   public void onProviderDisabled(String provider){}
   @SuppressWarnings("deprecation") public void onStatusChanged(String provider,int status,Bundle extras){}
  };
  int subscribed=0;
  try{if(gps){locationManager.requestLocationUpdates(LocationManager.GPS_PROVIDER,1000L,0f,locationListener,Looper.getMainLooper());subscribed++;}}catch(Exception ignored){}
  try{if(network){locationManager.requestLocationUpdates(LocationManager.NETWORK_PROVIDER,1000L,0f,locationListener,Looper.getMainLooper());subscribed++;}}catch(Exception ignored){}
  if(subscribed==0){finishLocation(null,"Cannot start Android location services. Check permissions and retry.");return;}
  locationTimeout=()->{if(locationRequest!=null)finishLocation(bestLocation,bestLocation==null?"No fresh location fix. Move outdoors with a clear view of the sky and retry.":null);};
  gpsHandler.postDelayed(locationTimeout,35000);
 }
 private void clearLocation(){
  if(locationTimeout!=null)gpsHandler.removeCallbacks(locationTimeout);
  if(networkFallback!=null)gpsHandler.removeCallbacks(networkFallback);
  if(locationManager!=null&&locationListener!=null)try{locationManager.removeUpdates(locationListener);}catch(Exception ignored){}
  locationListener=null;locationTimeout=null;networkFallback=null;bestLocation=null;
 }
 private void finishLocation(Location loc,String error){
  String id=locationRequest;locationRequest=null;clearLocation();
  if(id==null||web==null)return;
  try{JSONObject payload=new JSONObject();if(loc==null)payload.put("error",error!=null?error:"Location unavailable");
   else{payload.put("latitude",loc.getLatitude());payload.put("longitude",loc.getLongitude());payload.put("accuracy",loc.getAccuracy());payload.put("altitude",loc.hasAltitude()?Double.valueOf(loc.getAltitude()):JSONObject.NULL);payload.put("provider",loc.getProvider());}
   web.evaluateJavascript("window.GeoNativeLocationResult && window.GeoNativeLocationResult("+JSONObject.quote(id)+","+payload.toString()+")",null);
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
  @JavascriptInterface public void openLocationSettings(){runOnUiThread(()->startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:"+getPackageName()))));}
  @JavascriptInterface public void saveText(String name,String data,String mime){if(name.length()<200)save(name,data.getBytes(StandardCharsets.UTF_8),mime);}
  @JavascriptInterface public void savePhoto(String name,String uri){try{if(uri.startsWith("data:image/jpeg;base64,"))save(name,android.util.Base64.decode(uri.substring(uri.indexOf(',')+1),android.util.Base64.DEFAULT),"image/jpeg");}catch(Exception e){runOnUiThread(()->msg("Could not save photo"));}}
 }
 @Override public void onBackPressed(){if(web.canGoBack())web.goBack();else super.onBackPressed();}
}
