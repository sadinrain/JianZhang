package com.jianzhang.ledger

import android.content.Context
import android.graphics.BitmapFactory
import android.net.Uri
import com.googlecode.tesseract.android.TessBaseAPI
import java.io.File
import java.time.LocalDate

internal object ScreenshotReader {
    fun read(c: Context, uri: Uri): PaymentText? {
        require(uri.scheme == "content")
        val options=BitmapFactory.Options().apply { inJustDecodeBounds=true }
        c.contentResolver.openInputStream(uri)!!.use { BitmapFactory.decodeStream(it,null,options) }
        require(options.outWidth in 1..16000 && options.outHeight in 1..16000)
        options.inSampleSize=1
        while (options.outWidth.toLong()*options.outHeight / options.inSampleSize / options.inSampleSize > 4000000) {
            options.inSampleSize*=2
        }
        options.inJustDecodeBounds=false
        val bitmap=c.contentResolver.openInputStream(uri)!!.use { BitmapFactory.decodeStream(it,null,options) } ?: return null
        val root=File(c.noBackupFilesDir,"ocr-v1")
        val dir=File(root,"tessdata").apply { mkdirs() }
        val api=TessBaseAPI()
        try {
            for (lang in listOf("chi_sim","eng")) {
                val file=File(dir,"$lang.traineddata")
                if (!file.isFile) {
                    val tmp=File(dir,"$lang.tmp")
                    c.assets.open("tessdata/${file.name}").use { src ->
                        tmp.outputStream().use { src.copyTo(it) }
                    }
                    check(tmp.renameTo(file))
                }
            }
            check(api.init(root.absolutePath,"chi_sim+eng"))
            val text=StringBuilder()
            for(mode in listOf(6,11)) { // Single block, then sparse text.
                api.pageSegMode=mode
                api.setImage(bitmap)
                // Sparse mode often finds the large price but misses short account names.
                text.append(api.getUTF8Text().orEmpty()).append('\n')
                val result=PaymentText.parse(text.toString(),LocalDate.now(),true)
                if (result!=null) return result
            }
            return null
        } finally {
            api.recycle()
            bitmap.recycle()
        }
    }
}
