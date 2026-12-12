-- Clothes Lib - By AuriaFoxGirl ^^
-- https://github.com/lua-gods/figuraLibraries/tree/main/clothes/
---@class auria.clothes
---@field copyTextures Texture[]?
---@field copyTexturesToggable {[string]: Texture}?
local lib = {}
---@class auria.clothes.handler
local clothesHandler = {}
clothesHandler.__index = clothesHandler
local emptyVec3 = vec(0, 0, 0)

---@overload fun(tbl: table): table
local function copyOutfit(tbl)
   local t = {}
   for i, v in pairs(tbl) do
      t[i] = v:copy()
   end
   return t
end

---@alias auria.clothes.modelpartData {
---[number]: ModelPart,
---uvSize: Vector2?,
---addToParent: boolean?,
---reUse: boolean?,
---texture: Texture?,
---}
---@alias auria.clothes.modelpartsData {[string]: auria.clothes.modelpartData}
---@alias auria.clothes.group {
---title: string,
---texture?: Texture,
---distance: number,
---models: ModelPart[],
---enableModels?: {[number]: {[1]: ModelPart, [2]: Vector2}[]},
---noColor: boolean[],
---colorMatrix?: auria.clothes.colorMatrixFunc,
---disableGroups: string[][],
---disableGroupsAll: string[],
---}
---@alias auria.clothes.groupData {
---clothesLimitX: number?,
---clothesLimitX: number,
---uvScale: Vector3,
---appliedColorMat: number[],
---textureSize: Vector2,
---}
---@alias auria.clothes.colorMatrixFunc fun(color: Vector3, i: number): Matrix4

---creates new clothes handler
---@param name string|fun(data: string) -- used in pings, if function, will be called when trying to sync
---@param textureSize Vector2
---@param modelpartsList auria.clothes.modelpartsData -- modelparts used for clothes layers should be cube or mesh
---@param groups auria.clothes.group[]
---@param defaultOutfit? {[string]: Vector4}
---@param configName? string -- if provided the clothes will be stored in config with this name
---@param allowCopy? boolean -- if enabled allows generating copy of clothes model with specific outfit
---@return auria.clothes.handler
function lib.new(name, textureSize, modelpartsList, groups, defaultOutfit, configName, allowCopy)
   ---@class auria.clothes.handler
   local obj = {
      groups = groups,
      textureSize = textureSize,
      configName = configName,
      ---@type {[any]: {[string]: Vector4}} -- if outfit exists in this table it will be used instead of selected clothes e.g. could be used to change outfit while in water, remember to update clothes after changing it
      outfitOverride = {},
      ---@type {[string]: auria.clothes.modelpartData}
      toggableModels = {},
      ---@type ModelPart[][]
      modelpartsCopy = {},
      ---@type {[string]: ModelPart[]}
      toggableModelsCopy = {},
      groupsData = {},
      renderedClothes = '',
      ---@type {[string]: Vector4}
      current = nil,
      ---@type string
      currentCompressed = nil,
      ---@type function?
      ping = nil,
      ---@type {[string]: {[string]: number}}
      appliedColorMatToggable = {},
      ---@type {[string]: ModelPart[]}[]
      groupsModelparts = {},
   }
   local groupsData = obj.groupsData
   setmetatable(obj, clothesHandler)
   if configName then
      obj.current = config:load(configName)
   end
   if type(obj.current) ~= 'table' then
      obj.current = copyOutfit(defaultOutfit)
   end
   for _, v in pairs(groups) do
      if not obj.current[v.title] then
         obj.current[v.title] = vec(0, 1, 1, 1)
      end
   end
   obj.currentCompressed = obj:compressOutfit()
   -- pings
   if type(name) == "string" then
      local pingName = "auria.clothes."..name
      pings[pingName] = function(data) obj:setFromCompressedOutfit(data) end
      obj.ping = pings[pingName]
   else
      obj.ping = name
   end
   -- create data for modelparts
   local groupsModelparts = obj.groupsModelparts
   local modelpartsData = {}
   for i, group in pairs(groups) do
      local groupData = {}
      groupsData[i] = groupData
      groupsModelparts[i] = {}
      groupData.appliedColorMat = {}
      groupData.textureSize = group.texture and group.texture:getDimensions() or vec(16, 16) 
      groupData.clothesLimitX = groupData.textureSize.x / textureSize.x
      groupData.uvScale = (textureSize / groupData.textureSize):augmented()
      for _, v in pairs(group.models or {}) do
         if not modelpartsData[v] then
            modelpartsData[v] = {}
         end
         table.insert(modelpartsData[v], i)
      end
      if group.enableModels then
         for _, list in pairs(group.enableModels) do
            for _, modelData in pairs(list) do
               local model = modelData[1]
               obj.toggableModels[model] = modelpartsList[model]
            end
         end
      end
   end
   for i, v in pairs(modelpartsList) do
      if v.texture then
         obj.appliedColorMatToggable[i] = {}
      end
   end
   -- generate modelparts
   for i, groupsInfo in pairs(modelpartsData) do
      local modelparts = modelpartsList[i]
      if modelparts.reUse then
         local k = groupsInfo[1]
         local group = groups[k]
         local tbl = {}
         groupsModelparts[k][i] = tbl
         for _, model in ipairs(modelparts) do
            model:visible(true)
               :setPrimaryTexture('CUSTOM', group.texture)
               :setSecondaryRenderType('NONE')
            table.insert(tbl, model)
         end
      else
         for _, model in ipairs(modelparts) do
            local expandDirs = {}
            for _, vertexGroup in pairs(model:getAllVertices()) do
               for _, vertex in pairs(vertexGroup) do
                  local id = tostring(vertex:getPos())
                  expandDirs[id] = (expandDirs[id] or emptyVec3) + vertex:getNormal()
               end
            end
            local modelsGroup = model:newPart('clothes_'..model:getName()):remove()
            for _, v in pairs(groupsInfo) do
               local group = groups[v]
               local newModel = model:copy('')
                  :visible(false)
                  :setPrimaryTexture('CUSTOM', group.texture)
                  :setSecondaryRenderType('NONE')
               local myGroupModels = groupsModelparts[v]
               if not myGroupModels[i] then
                  myGroupModels[i] = {}
               end
               table.insert(myGroupModels[i], newModel)
               modelsGroup:addChild(newModel)
               local dist = group.distance
               for _, vertexGroup in pairs(newModel:getAllVertices()) do
                  for _, vertex in pairs(vertexGroup) do
                     local pos = vertex:getPos()
                     vertex:setPos(pos + expandDirs[tostring(pos)] * dist)
                  end
               end
            end
            if modelparts.addToParent then
               model:getParent():addChild(modelsGroup)
            else
               model:addChild(modelsGroup)
            end
         end
      end
   end
   -- copy textures and modelparts
   if allowCopy then
      local texCopy = {}
      for i, group in pairs(groups) do
         local tex = group.texture
         if tex then
            if group.colorMatrix then
               texCopy[i] = textures:copy(tex:getName()..".copy", tex)
            else
               texCopy[i] = tex
            end
         end
      end
      obj.copyTextures = texCopy
      local texturesCopy = {}
      for i, modelparts in pairs(modelpartsList) do
         local tex = modelparts.texture
         if tex then
            texturesCopy[i] = textures:copy(tex:getName()..".copy", tex)
         end
      end
      obj.copyTexturesToggable = texturesCopy

      obj.modelpartsCopy = {}
      for i, v in pairs(obj.groupsModelparts) do
         local tbl = {}
         obj.modelpartsCopy[i] = tbl
         for k, v2 in pairs(v) do
            local tbl2 = {}
            tbl[k] = tbl2
            for j, v3 in pairs(v2) do
               tbl2[j] = v3:copy("")
            end
         end
      end
      obj.toggableModelsCopy = {}
      for i, v in pairs(obj.toggableModels) do
         local tbl = {}
         obj.toggableModelsCopy[i] = tbl
         for k, v2 in ipairs(v) do
            tbl[k] = v2:copy("")
         end
      end
   end
   -- update
   if configName or defaultOutfit then
      obj:update()
   end
   -- return
   return obj
end

---@param self auria.clothes.handler
---@param outfit {[string]: Vector4}
---@param groupsModelparts {[string]: ModelPart[]}[]
---@param toggableModels auria.clothes.modelpartsData
---@param allowColorMatrix boolean
local function updateRaw(self, outfit, groupsModelparts, toggableModels, allowColorMatrix)
   -- reset toggable models
   ---@type {[string]: {[1]: Vector2, [2]: Vector3, [3]: Matrix4}}
   local toggableModelsData = {}
   local toggableModelsPriority = {}
   for name, modelparts in pairs(toggableModels) do
      toggableModelsPriority[name] = -1
      for _, model in ipairs(modelparts) do
         model:visible(false)
      end
   end
   -- update layers
   local disabledGroups = {}
   for groupI, group in pairs(self.groups) do
      local groupData = self.groupsData[groupI]
      local current = outfit[group.title] or vec(0, 1, 1, 1)
      local id = current.x
      local idUv = id - 1
      local noColor = group.noColor and group.noColor[id]
      local color = noColor and vec(1, 1, 1) or current.yzw --[[@as Vector3]]
      local colorMat
      local myDist = group.distance
      if id < 1 then
         for _, modelparts in pairs(groupsModelparts[groupI]) do
            for _, model in pairs(modelparts) do
               model:visible(false)
            end
         end
      else
         local uv = vec(
            idUv % groupData.clothesLimitX,
            math.floor(idUv / groupData.clothesLimitX)
         )
         local uvMat = matrices.mat3()
         uvMat:translate(uv)
         uvMat:scale(groupData.uvScale)
         local modelColor = color
         local disableGroups = group.disableGroups and group.disableGroups[id]
         if disableGroups then
            for _, v in pairs(disableGroups) do
               disabledGroups[v] = myDist
            end
         end
         if group.disableGroupsAll then
            for _, v in pairs(group.disableGroupsAll) do
               disabledGroups[v] = myDist
            end
         end
         if group.colorMatrix and not noColor and allowColorMatrix then
            colorMat = group.colorMatrix(color, id)
            local tex = group.texture
            if tex then
               local texSize = self.textureSize
               local texUv = uv * self.textureSize
               local intColor = vectors.rgbToInt(color)
               if groupData.appliedColorMat[id] ~= intColor then
                  if groupData.appliedColorMat[id] then
                     groupData.appliedColorMat = {}
                     tex:restore()
                  end
                  groupData.appliedColorMat[id] = intColor
                  ---@diagnostic disable-next-line: redundant-parameter
                  tex:applyMatrix(texUv.x, texUv.y, texSize.x, texSize.y, colorMat, true)
                  tex:update()
               end
               modelColor = vec(1, 1, 1)
            end
         end
         for _, modelparts in pairs(groupsModelparts[groupI]) do
            for _, model in pairs(modelparts) do
               model:visible(true)
                  :color(modelColor)
                  :uvMatrix(uvMat)
            end
         end
      end
      local myToggableModels = group.enableModels and group.enableModels[id]
      if myToggableModels then
         for _, toggableModel in pairs(myToggableModels) do
            local name = toggableModel[1]
            if toggableModelsPriority[name] < myDist then
               toggableModelsPriority[name] = myDist
               toggableModelsData[name] = {
                  toggableModel[2], -- uv
                  color,
                  colorMat
               }
            end
         end
      end
   end
   if next(disabledGroups) then
      for groupI, group in pairs(self.groups) do
         local myDist = group.distance
         for name, modelparts in pairs(groupsModelparts[groupI]) do
            if disabledGroups[name] and disabledGroups[name] > myDist then
               for _, v in pairs(modelparts) do
                  v:setVisible(false)
               end
            end
         end
      end
   end
   for name, v in pairs(toggableModelsData) do
      local modelparts = self.toggableModels[name]
      local modelUv = v[1] * modelparts.uvSize
      local color = v[2]
      local colorMat = v[3]
      if modelparts.texture then
         local tex = modelparts.texture
         local appliedColor = self.appliedColorMatToggable[name]
         local id = tostring(v[1])
         if colorMat then
            local intColor = vectors.rgbToInt(color)
            if appliedColor[id] ~= intColor then
               if appliedColor[id] then
                  appliedColor = {}
                  self.appliedColorMatToggable[name] = appliedColor
                  tex:restore()
               end
               appliedColor[id] = intColor
               ---@diagnostic disable-next-line: redundant-parameter
               tex:applyMatrix(modelUv.x, modelUv.y, modelparts.uvSize.x, modelparts.uvSize.y, colorMat, true)
               tex:update()
            end
            color = vec(1, 1, 1)
         elseif allowColorMatrix and appliedColor[id] then
            tex:restore():update()
            self.appliedColorMatToggable[name] = {}
         end
      end
      for _, model in ipairs(toggableModels[name]) do
         model:visible(true)
            :color(color)
            :uvPixels(modelUv)
      end
   end
end

---updates clothes, returns self for chaining
---@param ignoreChangeFunc? boolean -- if true clothes change function will be ignored
function clothesHandler:update(ignoreChangeFunc)
   local outfit = self.current
   outfit = select(2, next(self.outfitOverride)) or outfit
   local newRenderedClothes = self:compressOutfit(outfit)
   if self.renderedClothes == newRenderedClothes then
      return
   end
   self.renderedClothes = newRenderedClothes
   updateRaw(self, outfit, self.groupsModelparts, self.toggableModels, true)
   -- call update func
   if self.clothesChangeFunc and not ignoreChangeFunc then
      self.clothesChangeFunc()
   end
end

---@param outfit {[string]: Vector4}
---@return ModelPart
function clothesHandler:makeCopyWithOutfit(outfit)
   if not self.copyTextures then
      error("copying is not enabled")
   end
   local rootModel = models:newPart(""):remove()
   local groupsModelparts = {}
   local toggableModels = {}
   for i, myModels in pairs(self.modelpartsCopy) do
      local tex = self.copyTextures[i]
      local myModelparts = {}
      groupsModelparts[i] = myModelparts
      for k, modelparts in pairs(myModels) do
         local tbl = {}
         myModelparts[k] = tbl
         for _, v in ipairs(modelparts) do
            local model = v:copy("")
            model:setPrimaryTexture('CUSTOM', tex)
            table.insert(tbl, model)
            rootModel:addChild(model)
         end
      end
   end
   for name, modelparts in pairs(self.toggableModelsCopy) do
      local tex = self.copyTexturesToggable[name]
      local myModels = {}
      toggableModels[name] = myModels
      for _, v in ipairs(modelparts) do
         local model = v:copy("")
         model:setPrimaryTexture('CUSTOM', tex)
         table.insert(myModels, model)
         rootModel:addChild(model)
      end
   end
   updateRaw(self, outfit, groupsModelparts, toggableModels, false)
   return rootModel
end

---compresses provided or current outfit, can be used when sending pings to make pings smaller
---@param outfit? table
---@return string
function clothesHandler:compressOutfit(outfit)
   outfit = outfit or self.current
   local tbl = {}
   for _, group in pairs(self.groups) do
      local v = outfit[group.title] or vec(0, 1, 1, 1)
      table.insert(tbl, string.char(v.x))
      table.insert(tbl, string.char(v.y * 255))
      table.insert(tbl, string.char(v.z * 255))
      table.insert(tbl, string.char(v.w * 255))
   end
   return table.concat(tbl)
end

---decompresses outfit and returns it
---@param compressed string
---@return {[string]: Vector4}
function clothesHandler:decompressOutfit(compressed)
   local tbl = {}
   local groups = self.groups
   for i = 1, #compressed, 4 do
      local k = (i + 3) / 4
      local v = vec(string.byte(compressed:sub(i, i + 3), 1, -1))
      tbl[groups[k].title] = v.x___ + v._yzw / 255
   end
   return tbl
end

---sets outfit from compressed outfit
---@param received string
---@param ignoreChangeFunc? boolean -- if true clothes change function will be ignored
---@return self
function clothesHandler:setFromCompressedOutfit(received, ignoreChangeFunc)
   if self.currentCompressed ~= received then
      self.currentCompressed = received
      self.current = self:decompressOutfit(received)
      self:update(ignoreChangeFunc)
   end
   return self
end

---sends ping to sync clothes and optionally saves current clothes to config, returns self for chaining
---@param saveConfig? boolean
function clothesHandler:sync(saveConfig)
   if saveConfig and self.configName then
      config:save(self.configName, self.current)
   end
   self.ping(
      self:compressOutfit(self.current)
   )
end

---sets cloth, when cloth type is 0 it will turn off cloth group, will automatically sync, returns self for chaining
---@param clothGroup string
---@param clothType? number
---@param color? Vector3
---@return self
function clothesHandler:setCloth(clothGroup, clothType, color)
   local current = self.current[clothGroup]
   if clothType then
      current.x = clothType
   end
   if color then
      current.yzw = color:copy()
   end
   self:sync(true)
   return clothesHandler
end

---returns current cloth and its color
---@param clothGroup string
---@return number
---@return Vector3
function clothesHandler:getCloth(clothGroup)
   local current = self.current[clothGroup]
   return current.x, current.yzw --[[@as Vector3]]
end

---sets current outift (selected clothes), syncs clothes, returns self for chaining
---@param tbl {[string]: Vector4}
function clothesHandler:setOutfit(tbl)
   self.current = copyOutfit(tbl)
   self:sync(true)
   return clothesHandler
end

-- returns current outfit
---@return {[string]: Vector4}
function clothesHandler:getOutfit()
   return copyOutfit(self.current)
end

---sets function that will be called when clothes are changed, this might run even if player is not loaded, make sure to check if player exists first when needed, returns self for chaining
---@param func? function
---@return self
function clothesHandler:onClothesChange(func)
   self.clothesChangeFunc = func
   return self
end

return lib