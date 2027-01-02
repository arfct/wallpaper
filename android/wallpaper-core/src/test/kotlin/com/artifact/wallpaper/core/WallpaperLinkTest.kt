package com.artifact.wallpaper.core

import java.io.File
import java.net.URLEncoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.double
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertNull
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Assumptions.assumeTrue
import org.junit.jupiter.api.Test

/** Holds links to the web's, `web/test/links.json`, where this module is beside it. */
class WallpaperLinkTest {
    private val links: JsonObject by lazy {
        val file = File("../../web/test/links.json")
        assumeTrue(file.isFile, "no web/test/links.json")
        Json.parseToJsonElement(file.readText()).jsonObject
    }

    private fun JsonObject.text(key: String) = get(key)?.jsonPrimitive?.content
    private fun open(parameters: String) = WallpaperLink.read("${WallpaperLink.SITE}?$parameters")
    private fun openOld(parameters: String) = WallpaperLink.read("${WallpaperLink.SITE}#$parameters")

    @Test fun readsAndWritesWhatTheWebDoes() {
        val cases = links["cases"]!!.jsonArray.map { it.jsonObject }
        assertTrue(cases.isNotEmpty())
        for (case in cases) {
            val link = case.text("link")!!
            val read = open(link)!!
            assertEquals(case.text("line"), ColorWallpaper.write(read.spec), link)
            assertEquals(case["light"]?.jsonArray?.map { it.jsonPrimitive.double }, read.spec.light?.let { listOf(it.x, it.y) }, link)
            assertEquals(case.text("image"), read.image, link)
            assertEquals(case["place"]?.jsonArray?.map { it.jsonPrimitive.double } .orEmpty().let { it + listOf(0.5, 0.5, 1.0, 0.0).drop(it.size) }, read.place.run { listOf(x, y, zoom, turn) }, link)
            assertEquals(case.text("written"), read.parameters())
            assertEquals(read, WallpaperLink.read(read.write()))
            assertEquals(read, open(URLEncoder.encode(link, "UTF-8")))
            assertEquals(read, openOld(link))
            assertEquals(read, openOld(URLEncoder.encode(link, "UTF-8")))
        }
    }

    @Test fun hexColorsAreSrgb() {
        val hex = links["hex"]!!.jsonObject
        val spec = open(hex.text("link")!!)!!.spec
        assertEquals(hex["colors"]!!.jsonArray.map { ColorWallpaper.parse(it.jsonPrimitive.content) }, listOf(spec.first, spec.second))
    }

    @Test fun whatIsNoWallpaperIsRefused() {
        for (link in links["refused"]!!.jsonArray) for (read in listOf(::open, ::openOld)) assertNull(read(link.jsonPrimitive.content), link.toString())
        for (bad in listOf("", "%", "hello", "light=0.1,0.2")) for (read in listOf(::open, ::openOld)) assertNull(read(bad), bad)
    }

    @Test fun anOlderLinkStillOpens() {
        for (old in links["old"]!!.jsonArray.map { it.jsonObject }) for (hash in listOf(old.text("hash")!!, URLEncoder.encode(old.text("hash")!!, "UTF-8"))) {
            assertEquals(old.text("written"), openOld(hash)!!.parameters())
        }
    }
}
