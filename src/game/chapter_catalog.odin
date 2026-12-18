package game

import chapters "../chapters"

ROOMS :: chapters.Campaign_Titles

campaign_goal :: chapters.Campaign_Goal
wind_title :: proc(id:int)->string { return chapters.Subchapter_Title(chapters.Wind_Titles,id) }
water_title :: proc(id:int)->string { return chapters.Subchapter_Title(chapters.Water_Titles,id) }
rhythm_title :: proc(id:int)->string { return chapters.Subchapter_Title(chapters.Rhythm_Titles,id) }
cable_title :: proc(id:int)->string { return chapters.Subchapter_Title(chapters.Cable_Titles,id) }
