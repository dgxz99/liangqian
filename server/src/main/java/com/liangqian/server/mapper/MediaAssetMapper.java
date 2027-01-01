package com.liangqian.server.mapper;

import com.liangqian.server.pojo.entity.MediaAsset;
import com.mybatisflex.core.BaseMapper;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;

import java.util.UUID;

/**
 * 统一媒体资源表 Mapper
 */
@Mapper
public interface MediaAssetMapper extends BaseMapper<MediaAsset> {

    /**
     * 按媒体 ID 查询未软删的有效媒体资源
     *
     * @param assetId 媒体资源 ID
     * @return 未软删的媒体资源，不存在或已软删时返回 null
     */
    @Select("SELECT * FROM media_assets WHERE id = #{assetId} AND deleted_at IS NULL LIMIT 1")
    MediaAsset findActiveById(@Param("assetId") UUID assetId);
}
